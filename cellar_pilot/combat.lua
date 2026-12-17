local Nav = include("navigation")
local Breakout = include("breakout")
local Aim = include("aim")
local Rush = include("rush")
local Combat = {}
local abs, min, max, sqrt = math.abs, math.min, math.max, math.sqrt
local moves = {{0,0}, {1,0}, {-1,0}, {0,1}, {0,-1}, {1,1}, {-1,1}, {1,-1}, {-1,-1}}

local function visible(map, x, y, tx, ty)
    local n = math.ceil(max(abs(tx-x), abs(ty-y))/20)
    for i=1,n-1 do
        if (map.cover or map.solid)[Nav.index(map, x+(tx-x)*i/n, y+(ty-y)*i/n)] then return false end
    end
    return true
end

-- Trace outwards from a fixed target along the four actual shot axes.
-- A pit can carry a tear without providing a place to stand. A solid tile
-- ends the lane, even when a diagonal line past its corner looks clear.
local function firingLane(map, seen, p, e, previous)
    local center=Nav.index(map,e.x,e.y)
    local best,score=nil,math.huge
    for _,step in ipairs({1,-1,map.width,-map.width}) do
        local horizontal=abs(step)==1
        local failed=previous and previous.failed==step
        for n=1,math.ceil(p.reach/40) do
            local i=center+step*n
            if horizontal and math.floor(i/map.width)~=math.floor(center/map.width) then break end
            if map.solid[i]==nil or ((map.cover or map.solid)[i] and (not p.beam or e.host)) then break end
            local node=seen[i]
            if node then
                local c=node.cell
                local d=horizontal and abs(c.x-e.x) or abs(c.y-e.y)
                local offset=horizontal and e.y-c.y or e.x-c.x
                -- Stay inside the walkable strip, even for an off-centre nest.
                local adjust=max(-8,min(8,offset))
                local effort=node.steps*12+abs(d-p.range)*0.55+max(0,85-d)
                -- Try a different side first. With only one opening, move
                -- closer in case the effective range was overestimated.
                local cost=failed and 1000+d or effort
                if e.host then
                    local stand=p.charge=="Azazel" and 85 or min(135,p.reach)
                    cost=cost+abs(d-stand)*1.4
                end
                if (e.nest or d>=p.size+e.size+6) and d<=p.reach and abs(offset-adjust)<e.size+2 and cost<score then
                    best={x=c.x+(horizontal and 0 or adjust),y=c.y+(horizontal and adjust or 0),
                        direction=step,steps=node.steps,effort=effort}
                    score=cost
                end
            end
        end
    end
    return best
end

-- Only progress on this target counts. Killing a spider or a new spawn
-- changing the room's total HP must not hide an ineffective firing lane.
local function trackLane(fight, target, lane)
    local progress=fight.lanes[target.id]
    if not progress then
        progress={}
        fight.lanes[target.id]=progress
    end
    if progress.direction~=lane.direction or progress.hp~=target.hp then
        progress.direction,progress.hp=lane.direction,target.hp
        progress.stalled=0
    end
    if lane.steps>1 and not target.host then return end
    progress.stalled=progress.stalled+1
    if progress.stalled>=(target.host and 150 or 90) then
        progress.failed,progress.stalled=lane.direction,0
        if target.host then progress.cooldown=75 end
    end
end

local function targetFor(map, seen, p, enemies, fight)
    local best, score, lane = nil, math.huge, nil
    for _, e in ipairs(enemies) do
        if e.vulnerable or e.fixed then
            local dx, dy = abs(e.x-p.x), abs(e.y-p.y)
            local cost = max(dx,dy) + min(dx,dy)*1.8 + min(30,e.hp)
            local blocked=not p.beam and not visible(map,p.x,p.y,e.x,e.y)
            if blocked then cost=cost+135 end
            local shot
            local i=Nav.index(map,e.x,e.y)
            local cover=map.solid[i-1] or map.solid[i+1] or map.solid[i-map.width] or map.solid[i+map.width]
            if e.fixed or (cover and abs(e.vx)+abs(e.vy)<0.5 and not p.beam and not p.spectral) then
                fight.lanes=fight.lanes or {}
                local previous=fight.lanes[e.id]
                local position=firingLane(map,seen,p,e,previous)
                if position then
                    -- Commit to the source unless another enemy is close.
                    if e.fixed then cost=(e.vulnerable and 55 or 300)+min(35,position.effort*0.25) end
                    if e.host then
                        -- Keep the opening we can hit instead of switching
                        -- to a raised head on the far side of the room.
                        cost=85+position.effort+min(dx,dy)*0.6
                        if e.vulnerable then cost=cost-48 end
                        if fight.focus==e.id then cost=cost-25 end
                    end
                    if previous and previous.cooldown and previous.cooldown>0 then
                        previous.cooldown=previous.cooldown-1
                        if not e.vulnerable then cost=cost+260 end
                    end
                    shot=position
                else
                    cost=cost+300
                end
            end
            -- A fixed spawner already has a lane commitment. Never let
            -- lock-on bias override the spiders blocking that lane.
            if e.id==fight.focus and not e.fixed and cost>65 then cost=cost-20 end
            if cost < score then best, score, lane = e, cost, shot end
        end
    end
    fight.focus=best and best.id
    return best,lane
end

local function lead(p, e)
    local t = p.beam and 2 or min(11, max(abs(e.x-p.x), abs(e.y-p.y)) / p.shot)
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
        if p.fan then cost=cost+max(0,min(p.range,170)-d)*4 end
        if cost < score and (p.beam or visible(map,c.x,c.y,x,y)) then
            score, best = cost, c
        end
    end
    return best or e
end

local function risk(p, x, y, threats, t, fromX, fromY)
    local total = 0
    for _, e in ipairs(threats) do
        local dx, dy = e.x+e.vx*t-x, e.y+e.vy*t-y
        if e.projectile then
            -- Measure closest approach *between* samples. A fast projectile
            -- can otherwise cross the whole player between two clear points.
            local rx,ry=e.vx*2-x+fromX,e.vy*2-y+fromY
            local u=max(0,min(1,(dx*rx+dy*ry)/max(0.01,rx*rx+ry*ry)))
            dx,dy=dx-u*rx,dy-u*ry
            local gap=sqrt(dx*dx+dy*dy)-p.size-e.size
            if gap<8 then
                local cost=(8-gap)^2*1.4+(gap<1.5 and 950 or 0)
                total=total+cost*((14-t)/12)^3
            end
        elseif t<=10 and not e.evacuating then
            local safe = p.size + e.size + e.buffer
            local squared = dx*dx + dy*dy
            if squared < safe*safe then
                local gap = sqrt(squared)-p.size-e.size
                local cost=(e.buffer-gap)^2*e.weight+(gap<2 and 800 or 0)
                total=total+cost*((12-t)/10)^3
            end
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
local function landingRisk(map,p,x,y,t)
    local cost=0
    for _,hit in ipairs(map.blasts) do
        local remaining=hit.time-t
        if hit.time>p.immune and remaining>=-2 then
            local gap=sqrt((x-hit.x)^2+(y-hit.y)^2)-p.size-88
            local shortfall=max(0,8-gap-max(0,remaining-4)*p.speed*0.58)
            cost=cost+shortfall^2*0.55
        end
    end
    return cost
end

local function steer(map, p, dest, target, threats)
    local best, bestCost = moves[1], math.huge
    local r = min(p.size,12)
    -- A new hazard or an entry door can overlap the initial footprint.
    -- Allow motion out of it instead of treating every move as a collision.
    local escaping = not fits(map,p.x,p.y,r)
    local ax, ay
    if target and (p.beam or (visible(map,p.x,p.y,target.x,target.y)
        and visible(map,dest.x,dest.y,target.x,target.y))) then
        ax, ay = lead(p,target)
    end
    -- When a projectile is close, also compare a short tap followed by
    -- braking. This lets us slip between two shots instead of crossing both.
    local count=p.incoming and #moves*2-1 or #moves
    for i=1,count do
        local move=moves[i>#moves and i-#moves+1 or i]
        local scale = (move[1]*move[2] == 0 and 1 or 0.7071)*p.speed
        local vx, vy = p.vx, p.vy
        local x, y = p.x, p.y
        local tx, ty = move[1]*scale, move[2]*scale
        local outside = escaping
        local cost = 0
        for t=2,(p.incoming and 12 or 10),2 do
            if i>#moves and t>4 then tx,ty=0,0 end
            local fromX,fromY=x,y
            -- Live movement advances position before applying the next
            -- acceleration. Integrate two updates per collision sample.
            local nx, ny = x+vx*1.88+tx*0.12, y+vy*1.88+ty*0.12
            vx, vy = vx*0.7744+tx*0.2256, vy*0.7744+ty*0.2256
            if fits(map,nx,ny,r) then
                x, y = nx, ny
                outside = false
            elseif outside then
                x, y = nx, ny
                cost = cost+10
            else
                if fits(map,nx,y,r) then x=nx else vx=0 end
                if fits(map,x,ny,r) then y=ny else vy=0 end
                if t<=10 then cost = cost+2 end
            end
            -- Distant near misses are uncertain. Keep imminent impacts
            -- dominant without retreating from every gap in a volley.
            if t>p.immune then
                cost = cost + risk(p,x,y,threats,t,fromX,fromY)
            end
            if #map.blasts>0 then cost=cost+landingRisk(map,p,x,y,t) end
            if t == 2 or t == (p.lookahead or 6) then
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

-- A close Host fires a three-way fan around frame 25. From a standstill
-- the player cannot clear its width after the tears have already appeared.
local function sidestep(map,p,enemies,fight)
    local slide=fight.slide
    if slide then
        slide.left=slide.left-1
        if slide.left>0 and fits(map,p.x+slide.x*16,p.y+slide.y*16,min(p.size,12)) then
            return {x=p.x+slide.x*80,y=p.y+slide.y*80}
        end
        fight.slide=nil
    end
    if p.immune>20 then return end
    local closest,distance=nil,185^2
    for _,e in ipairs(enemies) do
        if e.windup and e.windup>=15 and e.windup<=24 then
            local d=(e.x-p.x)^2+(e.y-p.y)^2
            if d<distance then closest,distance=e,d end
        end
    end
    if not closest then return end
    local horizontal=abs(closest.x-p.x)>abs(closest.y-p.y)
    local dx,dy=horizontal and 0 or 1,horizontal and 1 or 0
    local best=0
    for _,sign in ipairs({-1,1}) do
        local x,y=dx*sign,dy*sign
        local score=(p.vx*x+p.vy*y)*6
        for n=1,7 do
            if not fits(map,p.x+x*n*14,p.y+y*n*14,min(p.size,12)) then break end
            score=score+14
        end
        if score>best and score>30 then
            best=score
            fight.slide={x=x,y=y,left=38-closest.windup}
        end
    end
    slide=fight.slide
    if slide then return {x=p.x+slide.x*80,y=p.y+slide.y*80} end
end

function Combat.plan(map, seen, p, enemies, threats, goal, fight)
    -- Spiders can keep the total room HP changing while we circle the
    -- same nest. Try longer movement commitments if it stays undamaged.
    for _,e in ipairs(enemies) do
        if e.nest then
            fight.nests=fight.nests or {}
            local nest=fight.nests[e.id]
            if not nest or nest.hp~=e.hp then
                nest={hp=e.hp,age=0}
                fight.nests[e.id]=nest
            end
            nest.age=nest.age+1
            if nest.age%500>=250 then p.lookahead=8 end
        end
    end
    if (p.bullets or 0)>=4 then fight.fan=24 end
    if (fight.fan or 0)>0 then
        fight.fan=fight.fan-1
        p.fan=true
        p.range=max(p.range,min(190,p.reach-15))
    end
    local target,lane = targetFor(map,seen,p,enemies,fight)
    local primary=target
    local escapeX,escapeY = Breakout.move(map,p,enemies,threats,fight)
    local sx, sy = 0, 0
    if target then
        local x, y = lead(p,target)
        if abs(x-p.x) >= abs(y-p.y) then
            sx = x > p.x and 1 or -1
        else
            sy = y > p.y and 1 or -1
        end
        -- Hold a charge through the closed phase and fire on the opening.
        if not target.vulnerable then
            if not p.charge then sx,sy=0,0
            elseif target.host then sx,sy=-sx,-sy end
        end
        if escapeX then return escapeX,escapeY,sx,sy,true,primary end
        if lane then
            -- Do not let the preferred standoff distance pull us back out
            -- of a short opening. Steering still dodges incoming threats.
            if target.vulnerable or target.host then trackLane(fight,target,lane) end
            goal,target=lane,nil
        else
            local pivot = reposition(map,seen,p,target,enemies,fight)
            goal = pivot or firingPosition(map,seen,p,target)
            if pivot or (p.fan and max(abs(goal.x-p.x),abs(goal.y-p.y))>120) then target = nil end
        end
    elseif escapeX then return escapeX,escapeY,0,0,true end
    local dest = goal and Nav.waypoint(map,seen,p,goal) or p
    local dodge=#enemies>0 and (Rush.avoid(map,p,enemies,fits) or sidestep(map,p,enemies,fight))
    if dodge then dest,target=dodge,nil end
    local mx, my = steer(map,p,dest,target,threats)
    sx,sy=Aim.choose(map,p,enemies,primary,mx,my,fight,sx,sy)
    return mx,my,sx,sy,false,primary
end

return Combat
