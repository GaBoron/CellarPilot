local Nav = include("navigation")
local Breakout = {}
local abs, min, max, sqrt = math.abs, math.min, math.max, math.sqrt

local function fits(map,x,y,r)
    return map.cells[Nav.index(map,x-r,y-r)] and map.cells[Nav.index(map,x+r,y-r)]
        and map.cells[Nav.index(map,x-r,y+r)] and map.cells[Nav.index(map,x+r,y+r)]
end

-- Track a continuous heading with digital moves. Correct lateral drift
-- before it carries the player into the side of a narrow opening.
local function drive(lane,x,y,vx,vy)
    local lateral = (x+vx*3-lane.x)*lane.dy - (y+vy*3-lane.y)*lane.dx
    local ax = lane.dx*14-lateral*lane.dy
    local ay = lane.dy*14+lateral*lane.dx
    local threshold = max(abs(ax),abs(ay))*0.4142
    local mx = abs(ax)<threshold and 0 or (ax>0 and 1 or -1)
    local my = abs(ay)<threshold and 0 or (ay>0 and 1 or -1)
    return mx,my
end

-- Assess the whole crossing, counting a cluster of contacts as one hit
-- instead of charging for every monster on every frame of overlap.
local function evaluate(map,p,threats,lane)
    local x,y,vx,vy = p.x,p.y,p.vx,p.vy
    local first, last, exposure, clearance = nil,0,0,0
    local r = min(12,p.size)
    for t=1,math.ceil(110/p.speed)+3 do
        local mx,my = drive(lane,x,y,vx,vy)
        local speed = p.speed*(mx*my==0 and 1 or 0.7071)
        vx,vy = 0.75*vx+0.25*mx*speed,0.75*vy+0.25*my*speed
        if not fits(map,x+vx,y+vy,r) then break end
        x,y=x+vx,y+vy
        clearance = 120
        for _,e in ipairs(threats) do
            local dt = e.hp and min(t,10) or t
            local dx,dy = e.x+e.vx*dt-x,e.y+e.vy*dt-y
            local gap = sqrt(dx*dx+dy*dy)-e.size-p.size
            clearance = min(clearance,gap)
            if gap<1 and t>p.immune then
                first,last=first or t,t
            end
            exposure = exposure+max(0,10-gap)
        end
        local progress = (x-p.x)*lane.dx+(y-p.y)*lane.dy
        if progress>=65 and clearance>20 then
            local cost = exposure*0.08-clearance-progress*0.25
            if first then cost=cost+1000+(last-first)*10 end
            if (not first or last-first<25) and (not lane.cost or cost<lane.cost) then
                lane.cost,lane.frames,lane.risky=cost,t,first~=nil
            end
        end
    end
end

local function choose(map,p,threats)
    local best
    for i=0,31 do
        local a = i*math.pi/16
        local lane = {x=p.x,y=p.y,dx=math.cos(a),dy=math.sin(a)}
        evaluate(map,p,threats,lane)
        if lane.cost and (not best or lane.cost<best.cost) then best=lane end
    end
    return best
end

function Breakout.move(map,p,enemies,threats,fight)
    local close,nearest=0,math.huge
    for _,e in ipairs(enemies) do
        if not e.nest then
            local gap=sqrt((p.x-e.x)^2+(p.y-e.y)^2)-p.size-e.size
            if gap<32 then close=close+1 end
            nearest=min(nearest,gap)
        end
    end
    if close==0 and (not fight.lane or nearest>50) then
        fight.lane,fight.pinned,fight.blocked=nil,0,false
        return
    end
    fight.pinned=(fight.pinned or 0)+1
    fight.retry=max(0,(fight.retry or 0)-1)
    if not fight.lane and fight.retry==0 and (p.shield or p.immune>4 or fight.pinned>=6)
        and (close>=2 or nearest<8) then
        local lane=choose(map,p,threats)
        fight.blocked=not lane or lane.risky
        -- Give emergency items time to take effect before accepting contact.
        if lane and (not lane.risky or p.shield or (p.canTrade and fight.pinned>=10)) then
            fight.lane=lane
        else
            fight.retry=4
        end
    end
    local lane=fight.lane
    if lane then
        if lane.risky and not p.shield and p.immune==0 and not p.canTrade then
            fight.lane=nil
            return
        end
        local mx,my=drive(lane,p.x,p.y,p.vx,p.vy)
        lane.frames=lane.frames-1
        if lane.frames<=0 then fight.lane=nil end
        return mx,my
    end
end

return Breakout
