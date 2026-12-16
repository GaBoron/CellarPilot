local Nav = include("navigation")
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
        local cost = node.steps*14 + miss*2.7 + abs(d-p.range)*0.58
            + max(0,85+e.size-d)*3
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

-- Compare eight moves and braking against the same short prediction window.
-- The input changes velocity gradually, so a late dodge may still be a hit.
local function steer(map, p, dest, target, threats)
    local best, bestCost = moves[1], math.huge
    for _, move in ipairs(moves) do
        local scale = (move[1]*move[2] == 0 and 1 or 0.7071)*p.speed
        local vx, vy = move[1]*scale, move[2]*scale
        local cost = 0
        for t=2,10,2 do
            local drag = 3*(1-0.75^t)
            local x, y = p.x+vx*t+(p.vx-vx)*drag, p.y+vy*t+(p.vy-vy)*drag
            if not map.cells[Nav.index(map,x,y)] then
                cost = cost + (12-t)*320
                break
            end
            cost = cost + risk(p,x,y,threats,t) * (12-t)/10
            if t == 2 or t == 4 then
                cost = cost + sqrt((x-dest.x)^2+(y-dest.y)^2)
                if target and visible(map,p.x,p.y,target.x,target.y) then
                    local ax, ay = lead(p,target)
                    local dx, dy = abs(x-ax), abs(y-ay)
                    cost = cost + min(dx,dy)*1.4 + abs(max(dx,dy)-p.range)*0.32
                end
            end
        end
        if cost < bestCost then best, bestCost = move, cost end
    end
    return best[1], best[2]
end

function Combat.plan(map, seen, p, enemies, threats, goal)
    local target = targetFor(map,p,enemies)
    local sx, sy = 0, 0
    if target then
        local x, y = lead(p,target)
        if abs(x-p.x) >= abs(y-p.y) then
            sx = x > p.x and 1 or -1
        else
            sy = y > p.y and 1 or -1
        end
        goal = firingPosition(map,seen,p,target)
    end
    local dest = goal and Nav.waypoint(map,seen,p,goal) or p
    local mx, my = steer(map,p,dest,target,threats)
    return mx, my, sx, sy
end

return Combat
