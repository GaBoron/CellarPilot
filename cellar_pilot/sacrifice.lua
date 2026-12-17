-- Count half-hearts, never projected random rewards. The sixth hit can
-- teleport the player, and an angel can interrupt a payment with combat.
local Sacrifice={}
local C,H=CollectibleType,HeartSubType

local function healing(s)
    local player=s.player
    if player:GetActiveItem(0)==C.COLLECTIBLE_YUM_HEART and not player:NeedsCharge(0) then
        return 2
    end
    -- The normal healing policy can spend the Sun after two missing
    -- containers. Don't assume it will wait until the player is empty.
    if player:GetCard(0)==Card.CARD_SUN and not player:HasCollectible(C.COLLECTIBLE_ECHO_CHAMBER) then
        return math.min(4,math.max(0,s.role.maxRed-4))
    end
    return 0
end

-- The spike's VarData survives a room transition. Keep the confirmed
-- count per room as a fallback for hosts without that field.
function Sacrifice.observe(s,index,pos,count)
    local floor=s.progress.floor
    local live=type(count)=="number" and count>=0 and count%1==0
    local paid=math.max(floor.sacrifices[s.index] or 0,live and count or 0)
    floor.sacrifices[s.index]=paid
    s.spike={index=index,x=pos.X,y=pos.Y,paid=paid,live=live}
end

function Sacrifice.target(s,id,spare)
    local floor,role=s.progress.floor,s.role
    local current=s.spike and s.spike.live and s.index==id
    if s.flat or s.racing or s.lowGate or s.normalGate or s.mirror or s.ascent
        or not role.canSacrifice or (floor.unknown and not current) then
        return
    end
    local paid=floor.sacrifices[id] or 0
    if paid>=11 then return end
    local cost=s.player:HasCollectible(C.COLLECTIBLE_WAFER) and 1 or 2
    local reserve=s.gate=="mausoleum" and 10 or 4
    if role.hp-cost<reserve then return end
    -- Spikes can consume soul hearts. Loose red hearts cannot refill them,
    -- or fund another payment if the red containers only cover the reserve.
    local refill=role.maxRed>=reserve+cost and (healing(s)+(spare or 0)) or 0
    local affordable=paid+math.floor((role.hp+refill-reserve)/cost)
    -- The eighth hit needs an immediate long retreat. A slow character
    -- without blast protection should settle for the previous payout.
    if paid<8 and s.player.MoveSpeed<0.9 and not s.player:HasCollectible(C.COLLECTIBLE_HOST_HAT)
        and not s.player:HasCollectible(C.COLLECTIBLE_PYROMANIAC) then
        affordable=math.min(7,affordable)
    end
    local keys=not s.keyComplete and (s.route=="Mega" or s.route=="Auto")
    local resources=s.coins<30 or (not role.soulCharge and s.player:CanPickSoulHearts())
    -- 8 is seven troll bombs. Never buy that hit alone. 12 risks
    -- involuntary Dark Room travel even if our current route is different.
    if paid<11 and affordable>=11 and keys then return 11 end
    if paid<10 and affordable>=10 and resources then return 10 end
    if paid<9 and affordable>=9 and keys then return 9 end
    if paid<7 and affordable>=7 then return 7 end
    if paid<6 and affordable>=6 then return 6 end
end

local redHearts={[H.HEART_HALF]=1,[H.HEART_FULL]=2,[H.HEART_DOUBLEPACK]=4,[H.HEART_SCARED]=2}

-- Only count loose, reachable, independent pickups. Reprice after each
-- actual heal. A heart behind a pit or the spike cannot fund the plan.
function Sacrifice.spareHearts(s,map,nav)
    if s.role.maxRed==0 then return 0 end
    local seen
    local total=0
    for _,e in ipairs(Isaac.GetRoomEntities()) do
        if e.Type==EntityType.ENTITY_PICKUP and e.Variant==PickupVariant.PICKUP_HEART
            and redHearts[e.SubType] then
            local item=e:ToPickup()
            if item.Price==0 and not item:IsShopItem() and (item.OptionsPickupIndex or 0)==0 then
                local pos=s.player.Position
                seen=seen or nav.reachable(map,{x=pos.X,y=pos.Y})
                if seen[nav.index(map,e.Position.X,e.Position.Y)] then
                    total=total+redHearts[e.SubType]
                end
            end
        end
    end
    return total
end

function Sacrifice.confirm(s,p,spike)
    -- With VarData available, the native counter alone is authoritative.
    -- Only infer a payment from lost HP when close to the intended spike.
    if not spike.live and (p.x-spike.x)^2+(p.y-spike.y)^2<=32^2 then
        s.progress.floor.sacrifices[s.index]=spike.paid+1
    end
end

return Sacrifice
