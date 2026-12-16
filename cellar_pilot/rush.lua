-- Leave an incoming boss's path before the ordinary short-range contact
-- cost can react. The same steering pass still handles bullets and walls.
local Rush={}
local abs,min,max,sqrt=math.abs,math.min,math.max,math.sqrt
-- At base speed it takes about 20 updates to move one boss diameter
-- from rest. Reserve a few more updates for slower characters and turns.
local horizon=26

local function approach(p,e)
    if not e.boss or e.animation=="CordPiece" then return end
    local dx,dy=p.x-e.x,p.y-e.y
    local distance=sqrt(dx*dx+dy*dy)
    local speed=sqrt(e.vx*e.vx+e.vy*e.vy)
    local radius=p.size+e.size
    local landing=e.animation=="JumpDown"
    local winding=e.animation=="BeforeSlide" or e.animation=="JumpUp"
        or (e.animation=="Slide" and speed<3)
        or (e.state==NpcState.STATE_JUMP and not landing)
    if winding or (landing and speed<3) then
        -- Aimed dashes lock on late. Build lateral speed while the boss
        -- is winding up. Once it jumps down, clear the landing point.
        if landing and distance>radius+78 then return end
        if distance<1 then
            local momentum=sqrt(p.vx*p.vx+p.vy*p.vy)
            if landing and momentum>0.1 then return 0,p.vx/momentum,p.vy/momentum,0,true end
            return 0,1,0,0,false
        end
        -- Before lock-on there is no velocity to rank competing attacks
        -- by. Estimate time to contact at a fast dash's nominal speed.
        return distance/12,dx/distance,dy/distance,0,landing
    end
    if speed<3 then return end
    local ux,uy=e.vx/speed,e.vy/speed
    local along=dx*ux+dy*uy
    local across=dy*ux-dx*uy
    local time=along/speed
    -- The player coasts for several updates before reversing. Account for
    -- this drift even when currently standing outside the charge corridor.
    local drift=(p.vy*ux-p.vx*uy)*min(7,max(0,time))
    if time<0 or time>horizon or min(abs(across),abs(across+drift))>radius+24 then return end
    return time,ux,uy,across,false
end

local function sideline(map,p,ux,uy,offset,landing,fits)
    local best,score=nil,-math.huge
    local function consider(x,y,sign,alignment)
        local room=0
        for n=1,8 do
            if not fits(map,p.x+x*n*12,p.y+y*n*12,min(p.size,12)) then break end
            room=n*12
        end
        -- Prefer the side we are already clearing. Reversing costs most
        -- of the player's stopping distance (velocity decays by 0.88).
        local value=room*alignment^2+sign*offset*2+(p.vx*x+p.vy*y)*8
        if room>0 and value>score then
            best,score={x=p.x+x*room,y=p.y+y*room},value
        end
        return room
    end
    local function heading(x,y,sign)
        -- A diagonal tangent can run into a wall after just a few pixels.
        -- Check sliding along that wall before reversing into the attack.
        if consider(x,y,sign,1)<96 and x~=0 and y~=0 then
            consider(x>0 and 1 or -1,0,sign,abs(x))
            consider(0,y>0 and 1 or -1,sign,abs(y))
        end
    end
    if landing then
        heading(ux,uy,0)
    end
    if not best then
        heading(-uy,ux,1)
        heading(uy,-ux,-1)
    end
    return best
end

function Rush.avoid(map,p,enemies,fits)
    if p.immune>horizon then return end
    local goal,soonest=nil,math.huge
    for _,e in ipairs(enemies) do
        local t,ux,uy,offset,landing=approach(p,e)
        if t and t<soonest and t+3>p.immune then
            local candidate=sideline(map,p,ux,uy,offset,landing,fits)
            if candidate then goal,soonest=candidate,t end
        end
    end
    return goal
end

return Rush
