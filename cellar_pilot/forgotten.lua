-- The skeleton owns the inventory and attacks. Its flying twin moves,
-- takes damage and picks the skeleton back up on contact.
local Forgotten={}
local Nav=include("navigation")
local T=PlayerType
local abs,min,max=math.abs,math.min,math.max

function Forgotten.pair(first,count,partner)
    local id=first:GetPlayerType()
    if id~=T.PLAYER_THEFORGOTTEN_B and id~=T.PLAYER_THESOUL_B then return end
    if (count~=1 and count~=2) or first.ControllerIndex==nil or not first.GetOtherTwin then return end
    local second=first:GetOtherTwin()
    if not second or second.ControllerIndex~=first.ControllerIndex or not second.GetOtherTwin then return end
    if count==2 and (not partner or GetPtrHash(partner)~=GetPtrHash(second)) then return end
    local other=second:GetOtherTwin()
    if not other or GetPtrHash(other)~=GetPtrHash(first) then return end
    if id==T.PLAYER_THESOUL_B then first,second=second,first end
    if first:GetPlayerType()==T.PLAYER_THEFORGOTTEN_B and second:GetPlayerType()==T.PLAYER_THESOUL_B then
        return first,second
    end
end

function Forgotten.profile(p,soul,fight,frame)
    local pos,v=soul.Position,soul.Velocity
    local d=(p.x-pos.X)^2+(p.y-pos.Y)^2
    local held=soul.GetHeldEntity and soul:GetHeldEntity()
    -- Vanilla has no GetHeldEntity. When carried, both bodies move
    -- together. Don't mistake the start of a throw for another pickup.
    local together=d<15^2 and (p.vx-v.X)^2+(p.vy-v.Y)^2<25
    local carrying=(held and GetPtrHash(held)==GetPtrHash(p.player)) or (not held and together)
    p.detached=not carrying
    p.bone={x=p.x,y=p.y,distance=math.sqrt(d)}
    p.x,p.y,p.vx,p.vy=pos.X,pos.Y,v.X,v.Y
    p.size,p.speed=soul.Size,max(2,soul.MoveSpeed*4.2)
    p.flying,p.role.flying=true,true
    p.immune=soul:GetDamageCooldown()
    p.shield=soul:HasInvincibility() and p.immune==0
    p.normal,p.charge,p.beam=false,nil,false
    p.range,p.reach,p.shot=135,230,15
    if carrying then
        fight.recoverSince=nil
    elseif not fight.recoverSince then
        fight.recoverSince=frame
    end
end

local function axis(dx,dy)
    if abs(dx)>abs(dy) then return dx>0 and 1 or -1,0 end
    return 0,dy>0 and 1 or -1
end

-- Tap toward enemies near the dropped body. The soul can retrieve it
-- independently. Stop firing just before contact to avoid an instant rethrow.
function Forgotten.recover(map,seen,p,enemies,frame,fight,clear)
    local b=p.bone
    if (clear or #enemies==0) and frame-fight.recoverSince>120 then return end
    local goal=b
    if not seen[Nav.index(map,b.x,b.y)] then
        local best=math.huge
        for _,node in pairs(seen) do
            local d=(node.cell.x-b.x)^2+(node.cell.y-b.y)^2
            if d<best then goal,best=node.cell,d end
        end
    end
    local sx,sy=0,0
    if not clear and b.distance>32 and frame>=(fight.nextThrow or 0) then
        local dist=math.huge
        for _,e in ipairs(enemies) do
            local dx,dy=e.x-b.x,e.y-b.y
            local gap=math.sqrt(dx*dx+dy*dy)-e.size
            if e.vulnerable and gap<dist then
                dist=gap
                sx,sy=axis(dx,dy)
            end
        end
        -- Tap for melee. Hold then release to throw the bone if another
        -- enemy keeps the soul away from its body.
        local cycle=dist<80 and 7 or 37
        local duration=dist<80 and 2 or 34
        if (frame-fight.recoverSince)%cycle>=duration then sx,sy=0,0 end
    end
    return goal,sx,sy
end

function Forgotten.throw(p,target,sx,sy,fight,frame)
    if p.detached or frame<(fight.nextThrow or 0) then return 0,0 end
    if target then
        if not target.vulnerable then return 0,0 end
        local t=min(12,max(abs(target.x-p.x),abs(target.y-p.y))/p.shot)
        local dx=target.x+target.vx*t-p.x-p.vx
        local dy=target.y+target.vy*t-p.y-p.vy
        if max(abs(dx),abs(dy))>p.reach+target.size or min(abs(dx),abs(dy))>target.size+15 then
            return 0,0
        end
        sx,sy=axis(dx,dy)
    end
    if sx~=0 or sy~=0 then fight.nextThrow=frame+7 end
    return sx,sy
end

return Forgotten
