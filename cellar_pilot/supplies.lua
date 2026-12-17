-- Translate inventory and room observations into effects and input requests.
local Supplies = {}
local C, K = CollectibleType, Card
local slot = ActiveSlot.SLOT_PRIMARY
local Effects = include("effects")
local Activation = include("activation")
local Valuation = include("valuation")
local Trinkets = include("trinkets")
local Catalog = include("catalog")
local active,cards,pills = Effects.active,Effects.cards,Effects.pills

local function pillKind(color,player,state)
    local base = color & PillColor.PILL_COLOR_MASK
    if base==0 or base==PillColor.PILL_GOLD then return end
    local pool = Game():GetItemPool()
    if pool:IsPillIdentified(base) then return pills[pool:GetPillEffect(base,player)] end
    -- Unknown colours stay unknown until used. Avoid a blind teleport
    -- near a route gate, while racing, or before securing room rewards.
    if not state or state.room~=RoomType.ROOM_DEFAULT or state.racing or state.greed
        or state.stage>4 or state.route~="Auto" or state.lowGate or state.role.fragile
        or state.role.preserve or state.role.maxRed<4 or color~=base
        or player:HasCollectible(C.COLLECTIBLE_FALSE_PHD)
        or player:HasCollectible(C.COLLECTIBLE_ECHO_CHAMBER) then return end
    local protected=player:HasCollectible(C.COLLECTIBLE_PHD) or player:HasCollectible(C.COLLECTIBLE_VIRGO)
        or player:HasCollectible(C.COLLECTIBLE_LUCKY_FOOT)
    if (protected and state.role.hp>=5) or (state.role.hp>=8 and state.role.soul>=2
        and player.MoveSpeed>=1 and player.Damage>=3.5) then
        return {sample=base}
    end
end

local function pocketValue(effect,state)
    local r=state.role
    if effect.sample then return 1 end
    if effect.mantle or effect.shield then return r.critical and 9 or 6 end
    if effect.red or effect.dropRed or effect.multiply=="red" then
        if r.red<r.maxRed and not (r.preserve or r.keeper or r.lost) then return r.critical and 9 or 6 end
        if not effect.hit and (r.maxRed==0 or r.keeper or r.lost) then return 0 end
    end
    if effect.soul or effect.dropSoul then
        if not (r.keeper or r.lost) and state.player:CanPickSoulHearts() then return r.critical and 9 or 6 end
        if not effect.cleanse then return 0 end
    end
    if effect.upgrade then
        if effect.upgrade=="speed" and state.player.MoveSpeed>=2 then return 0 end
        if effect.upgrade=="shot speed" and state.player.ShotSpeed>=1.6 then return 0 end
        return 6
    end
    if (effect.reveal and state.racing) or (effect.multiply=="keys" and state.seekKey) then return 7 end
    if effect.reroll or effect.army or effect.hit or effect.beam then return 5 end
    return 3+Effects.adjustment(effect,state.player)
end

function Supplies.pickup(v,sub,player,state)
    if v==PickupVariant.PICKUP_LIL_BATTERY and sub~=BatterySubType.BATTERY_GOLDEN
        and ((player:GetActiveItem(slot)>0 and player:NeedsCharge(slot))
        or (player:GetActiveItem(ActiveSlot.SLOT_POCKET)>0 and player:NeedsCharge(ActiveSlot.SLOT_POCKET))) then
        return 31,"Recharge"
    elseif v==PickupVariant.PICKUP_TAROTCARD or v==PickupVariant.PICKUP_PILL then
        if player:GetActiveItem(ActiveSlot.SLOT_POCKET)~=0 or player:GetActiveItem(ActiveSlot.SLOT_POCKET2)~=0
            or state.lowGate then return end
        local isCard=v==PickupVariant.PICKUP_TAROTCARD
        local card,color=player:GetCard(0),player:GetPill(0)
        if (card==K.CARD_FOOL and state.route=="Beast") or card==K.CARD_CRACKED_KEY then return end
        if isCard and sub==K.CARD_FOOL and state.route=="Beast" then return 4,"Save Fool" end
        if isCard and sub==K.CARD_CRACKED_KEY and not state.needFool and card==0 and color==0 then
            return 28,"Cracked key"
        end
        if state.needFool then return end
        local effect
        if isCard then effect=cards[sub] else effect=pillKind(sub,player,state) end
        if not effect then return end
        local value=pocketValue(effect,state)
        if value<=0 then return end
        if card~=0 or color~=0 then
            -- Require a strict improvement. Never exchange an unknown,
            -- reserved or copied effect for a nearby floor pickup.
            local equipped=active[player:GetActiveItem(slot)]
            if (equipped and equipped.copy)
                or player:GetCard(1)~=0 or player:GetPill(1)~=0 then return end
            local held=cards[card]
            if color~=0 then held=pillKind(color,player,state) end
            if not held or held.sample or value<pocketValue(held,state)+3 then return end
        end
        if effect.sample then return 69,"Try pill" end
        return 35-value,isCard and "Card" or "Pill"
    end
end

-- A permanent decision affects all held trinkets, including Mom's Purse.
local function canSmelt(s)
    local p,T=s.player,TrinketType
    local found=false
    for i=0,p:GetMaxTrinkets()-1 do
        local raw=p:GetTrinket(i)
        if raw~=0 then
            local id=raw & T.TRINKET_ID_MASK
            local tags=Catalog.read("trinket",id)
            if id==T.TRINKET_STORE_CREDIT or id==T.TRINKET_STRANGE_KEY or id==T.TRINKET_MISSING_POSTER
                or tags.risk or tags.autoUse or (Trinkets.score(raw,s) or 0)<4 then return false end
            found=true
        end
    end
    return found
end

local function canRecycle(s)
    if s.blind or #s.pedestals>0 or s.role.preserve or s.role.keeper or s.racing
        or s.room~=RoomType.ROOM_DEFAULT or (s.goal and s.goal.collect) then return false end
    local count=0
    for _,e in ipairs(Isaac.GetRoomEntities()) do
        if e.Type==EntityType.ENTITY_PICKUP then
            local item=e:ToPickup()
            if item.Price~=0 or item:IsShopItem() or (item.OptionsPickupIndex or 0)>0 then return false end
            if item.Variant~=PickupVariant.PICKUP_HEART or s.player:CanPickRedHearts()
                or (item.SubType~=HeartSubType.HEART_HALF and item.SubType~=HeartSubType.HEART_FULL) then
                return false
            end
            count=count+1
        end
    end
    return count>=3
end

-- Evaluate the whole room, including the item that would disappear if
-- another pedestal in a choice group were taken. Never trade a quest
-- piece or an unknown offer for a chance at improving its neighbor.
local protected={
    [C.COLLECTIBLE_KNIFE_PIECE_1]=true,[C.COLLECTIBLE_KNIFE_PIECE_2]=true,
    [C.COLLECTIBLE_KEY_PIECE_1]=true,[C.COLLECTIBLE_KEY_PIECE_2]=true,
    [C.COLLECTIBLE_POLAROID]=true,[C.COLLECTIBLE_NEGATIVE]=true,
    [C.COLLECTIBLE_DADS_NOTE]=true
}

local function rollValue(item,state)
    local id=item.SubType
    if protected[id] or (item.IsBlind and item:IsBlind()) then return end
    local cfg=Isaac.GetItemConfig():GetCollectible(id)
    if not cfg or not cfg.Quality or not cfg.HasTags or cfg:HasTags(ItemConfig.TAG_QUEST)
        or cfg:HasTags(ItemConfig.TAG_GUPPY) then return end
    local value=Valuation.value(id,state,cfg)
    -- A second active that would never replace the die is often a free
    -- reroll target. Preserve high-tier and route-specific tools.
    local held=active[state.player:GetActiveItem(slot)]
    if held and held.reroll and cfg.Type==ItemType.ITEM_ACTIVE and cfg.Quality<=2 and value<5
        and not Valuation.equip(id,state,cfg) then value=0 end
    return value,cfg.Quality
end

local function reroll(room,state)
    if state.blind or #state.pedestals==0 or state.lowGate or state.mirror then return false end
    local kind=state.player:GetPlayerType()
    if kind==PlayerType.PLAYER_ISAAC_B
        or (kind==PlayerType.PLAYER_ISAAC and state.player:HasCollectible(C.COLLECTIBLE_BIRTHRIGHT))
        or state.player:HasCollectible(C.COLLECTIBLE_GLITCHED_CROWN)
        or state.player:HasCollectible(C.COLLECTIBLE_BINGE_EATER) then return false end
    local r=room:GetType()
    local premium=r==RoomType.ROOM_ANGEL or r==RoomType.ROOM_SECRET
        or r==RoomType.ROOM_ULTRASECRET or r==RoomType.ROOM_PLANETARIUM
    local shop=r==RoomType.ROOM_SHOP
    local devil=r==RoomType.ROOM_DEVIL
    if not premium and not shop and not devil and r~=RoomType.ROOM_TREASURE and r~=RoomType.ROOM_BOSS
        and r~=RoomType.ROOM_CURSE and r~=RoomType.ROOM_DEFAULT and r~=RoomType.ROOM_CHALLENGE
        and r~=RoomType.ROOM_CHEST and r~=RoomType.ROOM_ARCADE and r~=RoomType.ROOM_SUPERSECRET then
        return false
    end
    if r==RoomType.ROOM_BOSS and state.stage>=2 and state.stage<=8 then
        for slot=0,7 do
            local door=room:GetDoor(slot)
            if door and door.TargetRoomType==RoomType.ROOM_ANGEL and door:IsOpen() then return false end
        end
    end
    local usable,expendable,renewableOnly=false,not (shop or devil),false
    for _,item in ipairs(state.pedestals) do
        if shop then
            if item.Price>0 and state.coins>=item.Price then usable=true end
        elseif devil then
            if Valuation.dealCost(state,item.Price) then usable=true end
        elseif item.Price~=0 or item:IsShopItem() then return false
        else usable=true end
        local value,quality=rollValue(item,state)
        if not value or item.OptionsPickupIndex==nil then return false end
        if value>0 or item.OptionsPickupIndex~=0 then expendable=false end
        if value>2 or (quality>=3 and value>0) then return false end
        if value==2 and not premium then
            -- Keep a cheap item that solves a current need. A plain
            -- quality-two item can use a rechargeable die, not a rare rune.
            if quality<2 then return false end
            renewableOnly=true
        end
    end
    return usable,expendable,renewableOnly
end

function Supplies.prepare(room,state,goals)
    local player=state.player
    if state.room==RoomType.ROOM_TREASURE and not state.mirror then
        state.progress.floor.treasureOpened=true
    end
    local function rolls(id)
        local effect=active[id]
        return effect and (effect.reroll or effect.eliminate)
    end
    local held=cards[player:GetCard(0)]
    if (not Activation.reliable(player) or (not rolls(player:GetActiveItem(slot))
        and not rolls(player:GetActiveItem(ActiveSlot.SLOT_POCKET))))
        and not (held and held.reroll) then return end
    state.reroll,state.expendable,state.renewableOnly=reroll(room,state)
    if not state.reroll then return end
    -- Recharge before approaching a pedestal that would be rerolled.
    for _,candidate in ipairs(goals) do
        if candidate.variant==PickupVariant.PICKUP_LIL_BATTERY
            or (candidate.variant==PickupVariant.PICKUP_KEY and candidate.sub==KeySubType.KEY_CHARGED) then
            candidate.rank=8
        end
    end
end

-- A single fast hit can pass completely through the player between the
-- current frame and a four-frame lookahead. Keep dodgeable near misses
-- for steering and reserve shields for the inner collision corridor.
function Supplies.imminent(player,p,threats)
    if p.shield or p.immune>0 then return end
    for _,e in ipairs(threats) do
        local hit=e.impact
        if hit and hit.time<=7 then
            local radius=88+p.size-hit.time*p.speed
            if radius>0 and (p.x-hit.x)^2+(p.y-hit.y)^2<radius^2
                and not player:HasCollectible(C.COLLECTIBLE_HOST_HAT)
                and not player:HasCollectible(C.COLLECTIBLE_PYROMANIAC) then return "blast" end
        elseif not hit and not e.harmless and (e.projectile or e.boss) then
            local x,y=e.x-p.x,e.y-p.y
            local vx,vy=e.vx-p.vx,e.vy-p.vy
            local approach=-(x*vx+y*vy)
            if approach>0 then
                local t=math.min(4,approach/(vx*vx+vy*vy))
                local radius=p.size+e.size-0.08*p.speed*t*t
                if radius>0 and (x+t*vx)^2+(y+t*vy)^2<radius^2 then
                    return e.projectile and "shot" or "contact"
                end
            end
        end
    end
end

local function context(player,p,room,state,enemies,threats,fight)
    local red=player:GetHearts()
    local level=Game():GetLevel()
    local coins=player:GetNumCoins()
    local effects=player:GetEffects()
    local ctx={
        needsCharge=player:GetActiveItem(0)>0 and player:NeedsCharge(0),
        exploring=state and state.room==RoomType.ROOM_DEFAULT and not state.greed,
        nearest=math.huge,nearby=0,charges=0,bullets=p.bullets or 0,
        tears=p.tears and #p.tears or 0,bloodBonus=p.role.bloodBonus,
        shotSpeed=player.ShotSpeed,fragile=p.role.fragile,
        redUser=not p.role.keeper and not p.role.lost and not p.role.preserve and p.role.maxRed>0,
        coins=coins,coinReserve=p.role.keeper and 30 or (level:GetStage()<=6 and 15 or 5),
        mantle=effects.HasCollectibleEffect and effects:HasCollectibleEffect(C.COLLECTIBLE_HOLY_MANTLE),
        coinHeal=p.role.keeper and red<p.role.maxRed,
        familiars=p.role.id==PlayerType.PLAYER_LILITH or p.familiar,
        targets=0,total=0,health={},boss=room:GetType()==RoomType.ROOM_BOSS,
        clear=not not state,danger=p.imminent~=nil,protected=p.shield or p.immune>0,
        critical=p.hp<=2,red=red,missing=math.max(0,player:GetMaxHearts()-red),
        canSoul=not p.role.keeper and not p.role.lost and player:CanPickSoulHearts(),
        canBlack=not p.role.keeper and not p.role.lost and player:CanPickBlackHearts(),
        cursed=Game():GetLevel():GetCurses()~=0,
        damage=math.max(0.5,player.Damage),speed=player.MoveSpeed,
        slowPlayer=player.MoveSpeed<1,grounded=not player.CanFly,
        homing=Effects.hasHoming(player),
        fullDamage=Game():GetLevel():GetStage()>=LevelStage.STAGE4_1
            and not player:HasCollectible(C.COLLECTIBLE_WAFER),
        multiply={}
    }
    ctx.freeHeal=p.role.preserve or p.role.lost or p.role.keeper or (state and state.redAvailable)
    if state then
        local floor=state.progress.floor
        ctx.premium=state.room==RoomType.ROOM_SECRET or state.room==RoomType.ROOM_ANGEL
            or state.room==RoomType.ROOM_ULTRASECRET or state.room==RoomType.ROOM_PLANETARIUM
        ctx.blind=state.blind
        ctx.jarHearts=player.GetJarHearts and player:GetJarHearts() or 0
        ctx.canBone=player.CanPickBoneHearts and player:CanPickBoneHearts()
        ctx.swap=not state.golden and not player:HasGoldenBomb()
            and ((state.seekKey and state.bombs>=3 and state.reserveBombs==0)
                or (state.keys>=3 and state.bombs==0 and state.reserveBombs>0))
        ctx.timedGate=state.room==RoomType.ROOM_DEFAULT and (state.racing or state.late)
            and ((state.route=="Rush" and state.stage==6)
                or ((state.route=="Hush" or state.route=="Void") and state.stage==8))
        ctx.needBomb,ctx.needKey=state.bombs<=state.reserveBombs,state.seekKey
        ctx.eternal=player.GetEternalHearts and player:GetEternalHearts()>0
        ctx.revealed=floor.revealed
        ctx.bossDone=floor.bossCleared and state.room~=RoomType.ROOM_BOSS
        ctx.gateHeal=state.normalGate
        ctx.rewardTaken=fight.sawReward and #state.pedestals==0
        ctx.justCollected=ctx.rewardTaken and player:GetCollectibleCount()>fight.sawReward
        ctx.expendable,ctx.loose=state.expendable,state.loose
        ctx.reroll=state.reroll
        ctx.renewableOnly=state.renewableOnly
        ctx.collect=state.goal and state.goal.collect
        ctx.stock=0
        local free=0
        for _,item in ipairs(state.pedestals) do
            if item.Price>0 and state.room==RoomType.ROOM_SHOP then ctx.stock=ctx.stock+1 end
            if item.Price==0 and not item:IsShopItem() and (item.OptionsPickupIndex or 0)==0 then free=free+1 end
        end
        ctx.duplicateItems=not state.blind and (ctx.stock>=2 or free>=2 or (ctx.premium and free>=1))
        local v=state.goal and state.goal.variant
        local V=PickupVariant
        ctx.duplicatePickup=v==V.PICKUP_GRAB_BAG or (v==V.PICKUP_HEART and ctx.critical)
            or (v==V.PICKUP_KEY and ctx.needKey) or (v==V.PICKUP_BOMB and ctx.needBomb)
        local bombs=player:GetNumBombs()
        ctx.multiply.keys=not state.golden and (state.keys==0 or (state.keys>=3 and state.keys<99))
        ctx.multiply.coins=coins>=15 and coins<99
        ctx.multiply.bombs=bombs>=3 and bombs<99
        return ctx
    end
    for _,e in ipairs(enemies) do
        if e.vulnerable and e.hp>0 then
            ctx.targets=ctx.targets+1
            ctx.health[ctx.targets]=e.hp
            ctx.total=ctx.total+e.hp
            Activation.geometry(ctx,p,e)
        end
        if e.boss then ctx.boss=true end
        if e.kind==EntityType.ENTITY_SATAN then ctx.satan=true end
        if e.kind==EntityType.ENTITY_MOM or e.kind==EntityType.ENTITY_MOMS_HEART then ctx.mom=true end
    end
    local incoming=0
    for _,e in ipairs(threats) do
        local dx,dy=e.x-p.x+(e.vx-p.vx)*4,e.y-p.y+(e.vy-p.vy)*4
        if dx*dx+dy*dy < (p.size+e.size+7)^2 then incoming=incoming+1 end
    end
    ctx.danger=ctx.danger or fight.blocked or (incoming>0 and (ctx.critical or incoming>=2))
    local shots=ctx.total/ctx.damage
    ctx.hard=(ctx.boss and shots>2) or (ctx.targets>=3 and shots>4) or shots>20
    return ctx
end

local function ready(player,index,effect)
    if Activation.ready(player,index,effect) then return true end
    -- The Battery can still accept charge when the first bar is full.
    if not effect or not effect.reroll or not player.GetActiveCharge
        or not player:HasCollectible(C.COLLECTIBLE_BATTERY) then return false end
    local cfg=Isaac.GetItemConfig():GetCollectible(player:GetActiveItem(index))
    return cfg and (cfg.MaxCharges or 0)>0 and player:GetActiveCharge(index)>=cfg.MaxCharges
end

function Supplies.choose(player,p,room,state,enemies,threats,fight,frame)
    if state and state.lowGate and not p.imminent then return end
    if state and #state.pedestals>0 then fight.sawReward=player:GetCollectibleCount() end
    if #enemies>0 then fight.mostEnemies=math.max(fight.mostEnemies or 0,#enemies) end
    -- Once requested, a button is disarmed until the slot changes or
    -- its charge drops. Unusable or ignored inputs must not block travel.
    if fight.pending then
        for button,last in pairs(fight.pending) do
            if not Supplies.matches(player,last) then fight.pending[button]=nil end
        end
    end
    local cooling=frame<(fight.nextUse or 0)
    if cooling and not p.imminent then return end
    local id=player:GetActiveItem(slot)
    local card,color=player:GetCard(0),player:GetPill(0)
    local reliable=Activation.reliable(player)
    local primary=reliable and active[id]
    if primary and not ready(player,slot,primary) then primary=nil end
    local pocket=cards[card]
    if card==0 and color~=0 then pocket=pillKind(color,player,state) end
    local pocketSlot=ActiveSlot.SLOT_POCKET
    local secondary=player:GetActiveItem(pocketSlot)
    local useSecondary=reliable and card==0 and color==0 and player:GetActiveItem(ActiveSlot.SLOT_POCKET2)==0
        and active[secondary] and ready(player,pocketSlot,active[secondary])
    if useSecondary then pocket=active[secondary] end
    if not primary and not pocket then return end
    local ctx=context(player,p,room,state,enemies,threats,fight)
    ctx.kills=math.max(0,(fight.mostEnemies or 0)-#enemies)
    local chosen
    local function consider(effect,source,value,button)
        if not effect or (fight.pending and fight.pending[button]) then return end
        if p.imminent and (state or cooling) and not (effect.shield or effect.mantle) then return end
        if effect.sample then
            if not ctx.collect and #threats==0 and not fight.sampled and not chosen then
                chosen={kind="try pill",source=source,id=value,action=button,score=1}
            end
            return
        end
        local reusable=source=="Item" or source=="Pocket"
        local index=source=="Item" and slot or pocketSlot
        ctx.charges=reusable and player.GetActiveCharge and player:GetActiveCharge(index) or 0
        if state and effect.smelt then ctx.smelt=canSmelt(state) end
        if state and effect.recycle then ctx.recycle=canRecycle(state) end
        local score,kind=Effects.score(effect,ctx,reusable and not effect.singleUse)
        if not kind or (fight.used and frame<(fight.used[kind] or 0)) then return end
        if score>0 and (not chosen or score>chosen.score) then
            chosen={kind=kind,source=source,id=value,action=button,score=score,
                charge=(effect.partial or (reusable and effect.reroll)) and player.GetActiveCharge and ctx.charges,
                reserve=reusable and effect.reroll and player.GetBatteryCharge and player:GetBatteryCharge(index)}
        end
    end
    -- Reusable copies preserve the original. Echo Chamber can replay
    -- unknown effects, so leave the consumable itself untouched with it.
    local rune=(card>=K.RUNE_HAGALAZ and card<=K.RUNE_BLACK) or card==K.RUNE_SHARD
        or (card>=K.CARD_SOUL_ISAAC and card<=K.CARD_SOUL_JACOB)
    local special=card==K.CARD_DICE_SHARD or card==K.CARD_CRACKED_KEY or card==K.CARD_EMERGENCY_CONTACT
    local copy=reliable and not useSecondary and pocket and not pocket.sample and ((id==C.COLLECTIBLE_PLACEBO and color~=0)
        or (id==C.COLLECTIBLE_BLANK_CARD and card~=0 and not rune and not special)
        or (id==C.COLLECTIBLE_CLEAR_RUNE and rune))
    local emergency=ctx.danger or p.hp<=2
    if primary and primary.copy then primary=copy and pocket or nil end
    consider(primary,"Item",id,ButtonAction.ACTION_ITEM)
    if useSecondary then
        consider(pocket,"Pocket",secondary,ButtonAction.ACTION_PILLCARD)
    elseif (not copy or (not primary and emergency)) and pocket
        and not player:HasCollectible(C.COLLECTIBLE_ECHO_CHAMBER) then
        consider(pocket,card~=0 and "Card" or "Pill",card~=0 and card or color,ButtonAction.ACTION_PILLCARD)
    end
    if chosen then
        if chosen.kind=="try pill" then fight.sampled=true end
        if chosen.kind=="map" and state then state.progress.floor.revealed=true end
        if copy and chosen.source=="Item" then chosen.card,chosen.color=card,color end
        fight.pending=fight.pending or {}
        fight.pending[chosen.action]=chosen
        -- Never let a recent offensive use lock out an emergency shield.
        fight.used=fight.used or {}
        local lasting=chosen.kind=="damage" or chosen.kind=="homing" or chosen.kind=="resist"
            or chosen.kind=="spend" or chosen.kind=="flip" or chosen.kind=="reinforce"
        fight.used[chosen.kind]=lasting and math.huge or frame+(chosen.kind=="reroll" and 6 or 30)
        fight.nextUse=frame+3
        if state then fight.settle=frame+6 end
    end
    return chosen
end

-- Inventory can change between the decision and the game's input query.
function Supplies.matches(player,request)
    if request.source=="Bomb" then return player:GetNumBombs()>0 or player:HasGoldenBomb() end
    if (request.source=="Item" or request.source=="Pocket") and not Activation.reliable(player) then return false end
    if request.source=="Item" then
        if request.charge and player:GetActiveCharge(slot)~=request.charge then return false end
        if request.reserve and player:GetBatteryCharge(slot)~=request.reserve then return false end
        if request.card and (player:GetCard(0)~=request.card or player:GetPill(0)~=request.color) then
            return false
        end
        return player:GetActiveItem(slot)==request.id and ready(player,slot,active[request.id])
    elseif request.source=="Pocket" then
        if request.charge and player:GetActiveCharge(ActiveSlot.SLOT_POCKET)~=request.charge then return false end
        if request.reserve and player:GetBatteryCharge(ActiveSlot.SLOT_POCKET)~=request.reserve then return false end
        return player:GetCard(0)==0 and player:GetPill(0)==0
            and player:GetActiveItem(ActiveSlot.SLOT_POCKET)==request.id
            and ready(player,ActiveSlot.SLOT_POCKET,active[request.id])
    elseif request.source=="Card" then
        return player:GetCard(0)==request.id
    end
    return player:GetCard(0)==0 and player:GetPill(0)==request.id
end

return Supplies
