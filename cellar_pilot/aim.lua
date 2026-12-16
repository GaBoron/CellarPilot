-- Predict the closest approach of a normal tear and a moving target.
-- Keep movement independent so a dodge can turn into a shot at another foe.
local Aim={}
local Nav=include("navigation")
local abs,max,sqrt=math.abs,math.max,math.sqrt
local axes={{1,0},{-1,0},{0,1},{0,-1}}

local function clear(map,x,y,vx,vy,t)
    local n=math.ceil(max(abs(vx),abs(vy))*t/10)
    for i=1,n-1 do
        local u=t*i/n
        if (map.cover or map.solid)[Nav.index(map,x+vx*u,y+vy*u)] then return false end
    end
    return true
end

local function intercept(map,p,e,x,y,vx,vy)
    local dx,dy=e.x-x,e.y-y
    local rx,ry=vx-e.vx,vy-e.vy
    local t=(dx*rx+dy*ry)/max(1,rx*rx+ry*ry)
    if t<=0 or t*p.shot>p.reach then return end
    local miss=sqrt((dx-rx*t)^2+(dy-ry*t)^2)
    if miss>e.size+1 or not clear(map,x,y,vx,vy,t) then return end
    return miss+t*0.35,t
end

local function covered(map,p,e)
    if not p.tears then return false end
    local hp=e.hp
    for _,tear in ipairs(p.tears) do
        if tear.damage>0 then
            local _,t=intercept(map,p,e,tear.x,tear.y,tear.vx,tear.vy)
            if t and t<15 then hp=hp-tear.damage end
            if hp<=0 then return true end
        end
    end
    return false
end

function Aim.choose(map,p,enemies,primary,mx,my,fight,sx,sy)
    if not primary or not p.normal then return sx,sy end
    local speed=p.speed*(mx*my==0 and 1 or 0.7071)
    local vx,vy=p.vx*0.88+speed*mx*0.12,p.vy*0.88+speed*my*0.12
    local x,y=p.x+p.vx,p.y+p.vy
    local best,score=nil,math.huge
    for _,axis in ipairs(axes) do
        local ax,ay=axis[1],axis[2]
        local inherited=p.player:GetTearMovementInheritance(Vector(ax,ay))
        -- The API reports current drift. Estimate the small change between
        -- this update and the engine applying the next directional input.
        local tx=ax*p.shot+inherited.X+(vx-p.vx)*0.5
        local ty=ay*p.shot+inherited.Y+(vy-p.vy)*0.5
        for _,e in ipairs(enemies) do
            if e.vulnerable and (e.x-x)*ax+(e.y-y)*ay>0 then
                local cost=intercept(map,p,e,x,y,tx,ty)
                if cost and not covered(map,p,e) then
                    if e==primary then cost=cost-7 end
                    if cost<score then best,score=axis,cost end
                end
            end
        end
    end
    if best then
        fight.waitShot=0
        return best[1],best[2]
    end
    -- Preserve emergency fire and bounded retries for unexpected tear
    -- modifiers or erratic enemies that never match the linear model.
    fight.waitShot=(fight.waitShot or 0)+1
    local d=max(abs(primary.x-p.x),abs(primary.y-p.y))
    if d<45 or (fight.waitShot>=45 and d<=p.reach and
        clear(map,p.x,p.y,primary.x-p.x,primary.y-p.y,1)) then
        fight.waitShot=0
        return sx,sy
    end
    return 0,0
end

return Aim
