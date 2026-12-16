-- The engine fires on release, in the last held direction. Keep charging
-- through movement and target changes, then line up before releasing.
local Charge={}
local W,C=WeaponType,CollectibleType
local min,max,abs=math.min,math.max,math.abs

function Charge.profile(p,player)
    local azazel=p.role.id==PlayerType.PLAYER_AZAZEL
    local knife=player:HasWeaponType(W.WEAPON_KNIFE)
    local beam=player:HasWeaponType(W.WEAPON_BRIMSTONE)
    if knife then
        p.charge="Knife"
        p.reach=max(85,min(300,player.TearRange*0.65))
        p.range=min(135,p.reach*0.78)
    elseif beam or (azazel and not p.normal and not player:HasWeaponType(W.WEAPON_LASER)) then
        p.beam=true
        local short=azazel and not player:HasCollectible(C.COLLECTIBLE_BRIMSTONE)
        p.charge=short and "Azazel" or "Beam"
        p.reach=short and min(125,max(90,player.TearRange)) or 900
        p.range=short and p.reach*0.77 or 195
    elseif player:HasWeaponType(W.WEAPON_TECH_X) or player:HasWeaponType(W.WEAPON_MONSTROS_LUNGS) then
        p.charge="Charge"
    end
    if p.charge then p.normal=false end
    if p.beam and (player:HasCollectible(C.COLLECTIBLE_SOY_MILK)
        or player:HasCollectible(C.COLLECTIBLE_ALMOND_MILK)) then p.charge=nil end
end

local function ready(p,held)
    local player=p.player
    if REPENTOGON and player.GetWeapon then
        local weapon=player:GetWeapon(1)
        if weapon and weapon:GetMaxCharge()>0 then
            return weapon:GetCharge()>=weapon:GetMaxCharge() or held>180
        end
    end
    local delay=max(1,player.MaxFireDelay+1)
    if p.charge=="Knife" then return held>=math.ceil(delay*4)+2 end
    if p.beam then return held>=max(32,math.ceil(delay)+3) end
    return held>=max(14,math.ceil(delay*3.2))
end

function Charge.input(p,state,sx,sy,target,clear)
    if p.barrels then
        local dx,dy=sx,sy
        if state and state.held>0 then dx,dy=state.x,state.y end
        for _,b in ipairs(p.barrels) do
            local x,y=b.x-p.x,b.y-p.y
            if x*x+y*y<118^2 and x*dx+y*dy>0 and abs(x*dy-y*dx)<30 then
                -- Releasing a held charge would still fire into the barrel.
                if state and state.held>0 then return state.x,state.y,state end
                return 0,0,nil
            end
        end
    end
    if not p.charge or (clear and sx==0 and sy==0) then return sx,sy,nil end
    if not state or state.kind~=p.charge then
        state={kind=p.charge,held=0,release=0,x=0,y=0}
    end
    if state.release>0 then
        state.release=state.release-1
        return 0,0,state
    end
    -- Some enemies stay closed under sustained pressure. Give them
    -- a quiet interval, even when the preceding charge never fired.
    if target and target.host and not target.vulnerable and state.held>=105 then
        state.release,state.held,state.x,state.y=26,0,0,0
        return 0,0,state
    end
    if sx==0 and sy==0 then return state.x,state.y,state end
    local aligned=clear
    if target and target.vulnerable then
        local t=p.beam and 2 or min(8,max(abs(target.x-p.x),abs(target.y-p.y))/15)
        local x=target.x+target.vx*t-p.x-p.vx
        local y=target.y+target.vy*t-p.y-p.vy
        sx,sy=0,0
        if abs(x)>abs(y) then sx=x>0 and 1 or -1 else sy=y>0 and 1 or -1 end
        local width=target.size+(p.beam and 7 or 3)
        aligned=min(abs(x),abs(y))<=width and max(abs(x),abs(y))<=p.reach+target.size
    end
    if aligned and state.x==sx and state.y==sy and ready(p,state.held) then
        state.release,state.held,state.x,state.y=1,0,0,0
        return 0,0,state
    end
    state.held,state.x,state.y=state.held+1,sx,sy
    return sx,sy,state
end
return Charge
