-- Translate inventory and room observations into effects and input requests.
local Supplies = {}
local C, K = CollectibleType, Card
local slot = ActiveSlot.SLOT_PRIMARY
local Effects = include("effects")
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

local function emptyPocket(player)
    return player:GetCard(0)==0 and player:GetPill(0)==0
        and player:GetActiveItem(ActiveSlot.SLOT_POCKET)==0
        and player:GetActiveItem(ActiveSlot.SLOT_POCKET2)==0
end

function Supplies.pickup(v,sub,player,state)
    if v==PickupVariant.PICKUP_COLLECTIBLE and (active[sub] or sub==C.COLLECTIBLE_RED_KEY
        or (state.route=="Mega" and sub==C.COLLECTIBLE_DADS_KEY)) and player:GetActiveItem(slot)==0 then
        return 18,"Equip"
    elseif v==PickupVariant.PICKUP_LIL_BATTERY and sub~=BatterySubType.BATTERY_GOLDEN
        and ((player:GetActiveItem(slot)>0 and player:NeedsCharge(slot))
        or (player:GetActiveItem(ActiveSlot.SLOT_POCKET)>0 and player:NeedsCharge(ActiveSlot.SLOT_POCKET))) then
        return 31,"Recharge"
    elseif (v==PickupVariant.PICKUP_TAROTCARD or v==PickupVariant.PICKUP_PILL) and emptyPocket(player) then
        local isCard=v==PickupVariant.PICKUP_TAROTCARD
        if isCard and sub==K.CARD_FOOL and state.route=="Beast" then return 4,"Save Fool" end
        if isCard and sub==K.CARD_CRACKED_KEY and not state.needFool then return 28,"Cracked key" end
        if state.needFool then return end
        local effect
        if isCard then effect=cards[sub] else effect=pillKind(sub,player,state) end
        if not effect then return end
        if effect.sample then return 69,"Try pill" end
        local adjustment=Effects.adjustment(effect,player)
        if adjustment>=0 then return 32-adjustment,isCard and "Card" or "Pill" end
    end
end

-- One good or protected pedestal vetoes a room-wide reroll.
local function reroll(room,state)
    if not state or state.blind or #state.pedestals==0 or state.lowGate then return false end
    local kind=state.player:GetPlayerType()
    if kind==PlayerType.PLAYER_ISAAC_B
        or (kind==PlayerType.PLAYER_ISAAC and state.player:HasCollectible(C.COLLECTIBLE_BIRTHRIGHT))
        or state.player:HasCollectible(C.COLLECTIBLE_GLITCHED_CROWN)
        or state.player:HasCollectible(C.COLLECTIBLE_BINGE_EATER) then return false end
    local r=room:GetType()
    local premium=r==RoomType.ROOM_ANGEL or r==RoomType.ROOM_SECRET
    local shop=r==RoomType.ROOM_SHOP
    if not premium and not shop and r~=RoomType.ROOM_TREASURE and r~=RoomType.ROOM_BOSS then return false end
    if not premium and not shop and #state.pedestals>1 then return false end
    if r==RoomType.ROOM_BOSS and state.stage>=2 and state.stage<=8 then
        for slot=0,7 do
            local door=room:GetDoor(slot)
            if door and door.TargetRoomType==RoomType.ROOM_ANGEL and door:IsOpen() then return false end
        end
    end
    local usable=false
    for _,item in ipairs(state.pedestals) do
        if shop then
            if item.Price>0 and state.coins>=item.Price then usable=true end
        elseif item.Price~=0 or item:IsShopItem() then return false
        else usable=true end
        if item.OptionsPickupIndex~=0 then return false end
        local config=Isaac.GetItemConfig():GetCollectible(item.SubType)
        if not config or not config.Quality or config:HasTags(ItemConfig.TAG_QUEST)
            or config:HasTags(ItemConfig.TAG_GUPPY) then return false end
        local value=config.Quality+Effects.passiveValue(item.SubType,state,config)
        if value>(premium and 2 or 1) then return false end
    end
    return usable
end

function Supplies.prepare(room,state,goals)
    local player=state.player
    if player:GetActiveItem(slot)~=C.COLLECTIBLE_D6
        and player:GetActiveItem(ActiveSlot.SLOT_POCKET)~=C.COLLECTIBLE_D6 then return end
    state.reroll=reroll(room,state)
    if not state.reroll then return end
    -- Recharge before approaching a pedestal that would be rerolled.
    for _,candidate in ipairs(goals) do
        if candidate.variant==PickupVariant.PICKUP_LIL_BATTERY
            or (candidate.variant==PickupVariant.PICKUP_KEY and candidate.sub==KeySubType.KEY_CHARGED) then
            candidate.rank=8
        end
    end
end

local function context(player,p,room,state,enemies,threats,fight)
    local red=player:GetHearts()
    local ctx={
        needsCharge=player:GetActiveItem(0)>0 and player:NeedsCharge(0),
        exploring=state and state.room==RoomType.ROOM_DEFAULT and not state.greed,
        coinHeal=p.role.keeper and red<p.role.maxRed,
        familiars=p.role.id==PlayerType.PLAYER_LILITH or p.familiar,
        targets=0,total=0,health={},boss=room:GetType()==RoomType.ROOM_BOSS,
        clear=not not state,danger=false,protected=p.shield or p.immune>0,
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
        ctx.gateHeal=state.normalGate
        ctx.rewardTaken=fight.sawReward and #state.pedestals==0
        ctx.reroll=state.reroll
        ctx.collect=state.goal and state.goal.collect
        local coins,bombs=player:GetNumCoins(),player:GetNumBombs()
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
    ctx.danger=fight.blocked or (incoming>0 and (ctx.critical or incoming>=2))
    local shots=ctx.total/ctx.damage
    ctx.hard=(ctx.boss and shots>2) or (ctx.targets>=3 and shots>4) or shots>20
    return ctx
end

function Supplies.choose(player,p,room,state,enemies,threats,fight,frame)
    if state and state.lowGate then return end
    if state and #state.pedestals>0 then fight.sawReward=true end
    if frame<(fight.nextUse or 0) then return end
    local id=player:GetActiveItem(slot)
    local card,color=player:GetCard(0),player:GetPill(0)
    local primary=active[id]
    if primary and player:NeedsCharge(slot) then primary=nil end
    local pocket=cards[card]
    if card==0 and color~=0 then pocket=pillKind(color,player,state) end
    local pocketSlot=ActiveSlot.SLOT_POCKET
    local secondary=player:GetActiveItem(pocketSlot)
    local useSecondary=card==0 and color==0 and player:GetActiveItem(ActiveSlot.SLOT_POCKET2)==0
        and active[secondary] and not player:NeedsCharge(pocketSlot)
    if useSecondary then pocket=active[secondary] end
    if not primary and not pocket then return end
    local ctx=context(player,p,room,state,enemies,threats,fight)
    local chosen
    local function consider(effect,source,value,button)
        if not effect then return end
        if effect.sample then
            if not ctx.collect and #threats==0 and not fight.sampled and not chosen then
                chosen={kind="try pill",source=source,id=value,action=button,score=1}
            end
            return
        end
        if effect.changesBoss and not ctx.boss and not ctx.critical then return end
        if effect.changesReward and not (ctx.boss and ctx.rewardTaken) then return end
        local score,kind=Effects.score(effect,ctx,source=="Item" or source=="Pocket")
        if not kind or (fight.used and frame<(fight.used[kind] or 0)) then return end
        if score>0 and (not chosen or score>chosen.score) then
            chosen={kind=kind,source=source,id=value,action=button,score=score}
        end
    end
    -- Reusable copies preserve the original. Echo Chamber can replay
    -- unknown effects, so leave the consumable itself untouched with it.
    local rune=card>=K.RUNE_HAGALAZ and card<=K.RUNE_BLACK
    local copy=not useSecondary and pocket and not pocket.sample and ((id==C.COLLECTIBLE_PLACEBO and color~=0)
        or (id==C.COLLECTIBLE_BLANK_CARD and card~=0 and not rune)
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
        if copy and chosen.source=="Item" then chosen.card,chosen.color=card,color end
        -- Never let a recent offensive use lock out an emergency shield.
        fight.used=fight.used or {}
        local lasting=chosen.kind=="damage" or chosen.kind=="homing" or chosen.kind=="resist"
        fight.used[chosen.kind]=lasting and math.huge or frame+30
        fight.nextUse=frame+3
        if state then fight.settle=frame+6 end
    end
    return chosen
end

-- Inventory can change between the decision and the game's input query.
function Supplies.matches(player,request)
    if request.source=="Bomb" then return player:GetNumBombs()>0 or player:HasGoldenBomb() end
    if request.source=="Item" then
        if request.card and (player:GetCard(0)~=request.card or player:GetPill(0)~=request.color) then
            return false
        end
        return player:GetActiveItem(slot)==request.id and not player:NeedsCharge(slot)
    elseif request.source=="Pocket" then
        return player:GetCard(0)==0 and player:GetPill(0)==0
            and player:GetActiveItem(ActiveSlot.SLOT_POCKET)==request.id
            and not player:NeedsCharge(ActiveSlot.SLOT_POCKET)
    elseif request.source=="Card" then
        return player:GetCard(0)==request.id
    end
    return player:GetCard(0)==0 and player:GetPill(0)==request.id
end

return Supplies
