local Nav = include("navigation")
local Breakout = include("breakout")
local Combat = {}
local abs, min, max, sqrt = math.abs, math.min, math.max, math.sqrt
local moves = {{0,0}, {1,0}, {-1,0}, {0,1}, {0,-1}, {1,1}, {-1,1}, {1,-1}, {-1,-1}}

local function visible(map, x, y, tx, ty)
    local n = math.ceil(max(abs(tx-x), abs(ty-y))/20)
    for i=1,n-1 do
        if map.solid[Nav.index(map, x+(tx-x)*i/n, y+(ty-y)*i/n)] then return false end
    end
    return true
end

local function targetFor(map, p, enemies)
    local best, score = nil, math.huge
    for _, e in ipairs(enemies) do
        if e.vulnerable then
            local dx, dy = abs(e.x-p.x), abs(e.y-p.y)
            local cost = max(dx,dy) + min(dx,dy)*1.8 + min(30,e.hp)
            if not visible(map, p.x, p.y, e.x, e.y) then cost = cost + 135 end
            if cost < score then best, score = e, cost end
        end
    end
    return best
end

local function lead(p, e)
    local t = min(11, max(abs(e.x-p.x), abs(e.y-p.y)) / p.shot)
    return e.x+e.vx*t, e.y+e.vy*t
end

local function firingPosition(map, seen, p, e)
    local x, y = lead(p,e)
    local best, score = nil, math.huge
    for _, node in pairs(seen) do
        local c = node.cell
        local dx, dy = abs(x-c.x), abs(y-c.y)
        local d, miss = max(dx,dy), min(dx,dy)
        local cost = node.steps*12 + miss*2.7 + abs(d-p.range)*0.58
            + max(0,d-p.range)*1.5
            + max(0,min(85+e.size,p.range)-d)*3
        if cost < score and visible(map,c.x,c.y,x,y) then
            score, best = cost, c
        end
    end
    return best or e
end

local function risk(p, x, y, threats, t)
    local total = 0
    for _, e in ipairs(threats) do
        local dx, dy = e.x+e.vx*t-x, e.y+e.vy*t-y
        local safe = p.size + e.size + e.buffer
        local squared = dx*dx + dy*dy
        if squared < safe*safe then
            local gap = sqrt(squared)-p.size-e.size
            total = total + (e.buffer-gap)^2 * e.weight + (gap < 2 and 800 or 0)
        end
    end
    return total
end

local function fits(map, x, y, r)
    return map.cells[Nav.index(map,x-r,y-r)] and map.cells[Nav.index(map,x+r,y-r)]
        and map.cells[Nav.index(map,x-r,y+r)] and map.cells[Nav.index(map,x+r,y+r)]
end

-- Compare eight moves and braking against the same short prediction window.
-- The input changes velocity gradually, so a late dodge may still be a hit.
local function steer(map, p, dest, target, threats)
    local best, bestCost = moves[1], math.huge
    local r = min(p.size,12)
    -- A new hazard or an entry door can overlap the initial footprint.
    -- Allow motion out of it instead of treating every move as a collision.
    local escaping = not fits(map,p.x,p.y,r)
    local ax, ay
    if target and visible(map,p.x,p.y,target.x,target.y)
        and visible(map,dest.x,dest.y,target.x,target.y) then
        ax, ay = lead(p,target)
    end
    for _, move in ipairs(moves) do
        local scale = (move[1]*move[2] == 0 and 1 or 0.7071)*p.speed
        local vx, vy = p.vx, p.vy
        local x, y = p.x, p.y
        local tx, ty = move[1]*scale, move[2]*scale
        local outside = escaping
        local cost = 0
        for t=2,10,2 do
            -- Integrate two frames of 0.75 drag. Slide along obstacles so a
            -- blocked move still pays for any bullets that arrive afterwards.
            local nx, ny = x+vx*1.3125+tx*0.6875, y+vy*1.3125+ty*0.6875
            vx, vy = vx*0.5625+tx*0.4375, vy*0.5625+ty*0.4375
            if fits(map,nx,ny,r) then
                x, y = nx, ny
                outside = false
            elseif outside then
                x, y = nx, ny
                cost = cost+10
            else
                if fits(map,nx,y,r) then x=nx else vx=0 end
                if fits(map,x,ny,r) then y=ny else vy=0 end
                cost = cost+2
            end
            -- Distant near misses are uncertain. Keep imminent impacts
            -- dominant without retreating from every gap in a volley.
            if t>p.immune then
                cost = cost + risk(p,x,y,threats,t) * ((12-t)/10)^3
            end
            if t == 2 or t == 4 then
                cost = cost + sqrt((x-dest.x)^2+(y-dest.y)^2)
                if ax then
                    local dx, dy = abs(x-ax), abs(y-ay)
                    local d = max(dx,dy)
                    -- Close the distance before settling on a firing line.
                    cost = cost + min(dx,dy)*1.4 + abs(d-p.range)*0.32
                        + max(0,d-p.range-20)*1.1
                end
            end
        end
        if cost < bestCost then best, bestCost = move, cost end
    end
    return best[1], best[2]
end

-- If the same approach keeps failing, move sideways across the room before
-- computing the next firing lane. A new route can use another gap in cover.
local function reposition(map, seen, p, target, enemies, fight)
    local health = 0
    for _, e in ipairs(enemies) do health = health+e.hp end
    if health ~= fight.health then
        fight.health, fight.stalled, fight.pivot = health, 0, nil
    end
    fight.stalled = fight.stalled+1
    if fight.stalled == 130 then
        local horizontal = abs(target.x-p.x) >= abs(target.y-p.y)
        local best = 0
        for _, node in pairs(seen) do
            local c = node.cell
            local lateral = horizontal and abs(c.y-p.y) or abs(c.x-p.x)
            local score = min(240,lateral) - node.steps*12
                - max(0,140-sqrt((c.x-target.x)^2+(c.y-target.y)^2))
            if score > best then best, fight.pivot = score, c end
        end
    end
    local pivot = fight.pivot
    if pivot and (fight.stalled > 225 or not seen[Nav.index(map,pivot.x,pivot.y)]
        or (p.x-pivot.x)^2+(p.y-pivot.y)^2 < 24^2) then
        fight.pivot, fight.stalled = nil, 0
    end
    return fight.pivot
end

function Combat.plan(map, seen, p, enemies, threats, goal, fight)
    local target = targetFor(map,p,enemies)
    local escapeX,escapeY = Breakout.move(map,p,enemies,threats,fight)
    local sx, sy = 0, 0
    if target then
        local x, y = lead(p,target)
        if abs(x-p.x) >= abs(y-p.y) then
            sx = x > p.x and 1 or -1
        else
            sy = y > p.y and 1 or -1
        end
        if escapeX then return escapeX,escapeY,sx,sy,true end
        local pivot = reposition(map,seen,p,target,enemies,fight)
        goal = pivot or firingPosition(map,seen,p,target)
        if pivot then target = nil end
    elseif escapeX then return escapeX,escapeY,0,0,true end
    local dest = goal and Nav.waypoint(map,seen,p,goal) or p
    local mx, my = steer(map,p,dest,target,threats)
    return mx, my, sx, sy
end

return Combat
