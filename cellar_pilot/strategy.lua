-- Mechanics and policy are separate: the inventory describes what can be
-- opened, while the decisions below determine what is worth spending.
local Strategy = {finish=100}
local Supplies = include("supplies")
local Effects = include("effects")
local Routes = include("routes")
local Trinkets=include("trinkets")
local Pickup, RoomKind = PickupVariant, RoomType

Strategy.rooms = {
    [RoomKind.ROOM_PLANETARIUM]="Planetarium",
    [RoomKind.ROOM_TREASURE]="Treasure",
    [RoomKind.ROOM_BOSS]="Boss",
    [RoomKind.ROOM_DEFAULT]="Explore",
    [RoomKind.ROOM_MINIBOSS]="Miniboss", [RoomKind.ROOM_LIBRARY]="Library",
    [RoomKind.ROOM_SECRET]="Secret", [RoomKind.ROOM_SUPERSECRET]="Super secret",
    [RoomKind.ROOM_ULTRASECRET]="Ultra secret", [RoomKind.ROOM_CURSE]="Curse",
    [RoomKind.ROOM_SACRIFICE]="Sacrifice", [RoomKind.ROOM_CHALLENGE]="Challenge",
    [RoomKind.ROOM_ANGEL]="Angel", [RoomKind.ROOM_DEVIL]="Devil",
    [RoomKind.ROOM_SHOP]="Shop", [RoomKind.ROOM_ARCADE]="Arcade",
    [RoomKind.ROOM_GREED_EXIT]="Greed exit",
    [RoomKind.ROOM_CHEST]="Vault", [RoomKind.ROOM_BOSSRUSH]="Rush"
}

function Strategy.inventory(player, level, role)
    local keys = player:GetNumKeys()
    local clip = player:GetTrinketMultiplier(TrinketType.TRINKET_PAPER_CLIP)
    local golden = player:HasGoldenKey()
    local coinsOnly = player:HasCollectible(CollectibleType.COLLECTIBLE_PAY_TO_PLAY)
    local freeDoor = REPENTANCE_PLUS and clip >= 3 and not coinsOnly
    return {
        player=player, keys=keys, golden=golden,
        role=role,critical=role.critical,lost=role.lost,
        coins=player:GetNumCoins(),bombs=player:GetNumBombs(),
        freeDoor=freeDoor or (golden and not coinsOnly),
        blind=(level:GetCurses() & LevelCurse.CURSE_OF_BLIND) ~= 0,
        flat=player:HasTrinket(TrinketType.TRINKET_FLAT_FILE),
        -- Pay to Play converts locks to coin costs. Leave those to the user.
        unlock=freeDoor or (not coinsOnly and (golden or keys > 0)),
        freeChest=clip > 0 or (golden and not coinsOnly),
        spareKey=not coinsOnly and keys > 1,
        seekKey=not coinsOnly and not golden and keys == 0 and not freeDoor
    }
end

-- Lower tiers win. Within a tier, prefer fewer rooms of backtracking.
function Strategy.roomTier(door, state, needsKey)
    local kind = door.kind
    if door.branch then return Routes.branch(door,state) end
    local role=state.role
    if state.lowGate==door.id then return -12 end
    if state.seekSuper==door.id then return -2 end
    if kind==RoomKind.ROOM_GREED_EXIT and state.greed then return -2 end
    if kind==RoomKind.ROOM_ANGEL then return -6 end
    if kind==RoomKind.ROOM_DEVIL then
        -- Passing up the first deal keeps the guaranteed angel conversion.
        if state.route~="Mega" and (state.route=="Dark" or state.stage>=LevelStage.STAGE4_2
            or state.progress.devilVisited) then return -4 end
        return
    end
    if kind==RoomKind.ROOM_ULTRASECRET then return -3 end
    if kind==RoomKind.ROOM_SUPERSECRET then return -3 end
    if kind==RoomKind.ROOM_SECRET then return -1 end
    if door.red then return 0 end
    if state.racing and kind==RoomKind.ROOM_BOSS then return 0 end
    if kind == RoomKind.ROOM_PLANETARIUM then return 1 end
    if kind == RoomKind.ROOM_TREASURE then
        if state.route=="Mother" and door.locked and not state.freeDoor and state.stage<=2
            and not state.alt and state.keys<=1 then return end
        return 2
    end
    if not state.racing and state.autoUse then
        if kind==RoomKind.ROOM_CURSE then
            if door.side then return -2 end
            if state.progress.floor.secret[door.id] then return end
            local cost=(role.flying and 1 or 2)*(state.stage>=7 and 2 or 1)
            if state.flat or (not role.fragile and role.hp-cost>=5) then return 3 end
        elseif kind==RoomKind.ROOM_SACRIFICE then
            if role.canDonate and role.red>=8 and not state.flat then return 3 end
        elseif kind==RoomKind.ROOM_CHALLENGE then
            if not role.fragile and role.hp>=4 and state.player.Damage>=3.5 then return door.side and -2 or 3 end
        elseif kind==RoomKind.ROOM_ARCADE then
            if role.canDonate or state.coins>=20 then return 3 end
        elseif kind==RoomKind.ROOM_SHOP then
            local urgent=state.critical and state.coins>=5
            local stock=state.coins>=15 or (state.coins>=5 and (state.bombs==0 or state.keys==0))
            if (not door.locked or state.freeDoor or state.keys>=2 or (urgent and state.unlock))
                and (stock or urgent or state.player:HasTrinket(TrinketType.TRINKET_STORE_CREDIT)) then
                return urgent and 1 or 3
            end
        elseif kind==RoomKind.ROOM_LIBRARY or kind==RoomKind.ROOM_CHEST then
            if not door.locked or state.freeDoor or state.keys>=2 then return 3 end
        end
    end
    if kind == RoomKind.ROOM_DEFAULT and (needsKey or state.seekSuper) and not state.critical then return 3 end
    if kind == RoomKind.ROOM_BOSS then return 4 end
    if kind == RoomKind.ROOM_DEFAULT then return 5 end
    if kind == RoomKind.ROOM_MINIBOSS and not state.critical then return 6 end
end

local function canTakeHeart(player, sub)
    local heart = HeartSubType
    if sub == heart.HEART_BLACK then return player:CanPickBlackHearts() end
    if sub == heart.HEART_GOLDEN then return player:CanPickGoldenHearts() end
    if sub == heart.HEART_BONE then return player:CanPickBoneHearts() end
    if sub == heart.HEART_ROTTEN then return player:CanPickRottenHearts() end
    if sub == heart.HEART_ETERNAL then return true end
    if sub == heart.HEART_SOUL or sub == heart.HEART_HALF_SOUL then
        return player:CanPickSoulHearts()
    end
    return player:CanPickRedHearts() or (sub == heart.HEART_BLENDED and player:CanPickSoulHearts())
end

local function heartRank(state, sub)
    if not canTakeHeart(state.player,sub) then return end
    local heart = HeartSubType
    local base = state.critical and 0 or 20
    if sub == heart.HEART_GOLDEN then return 26 end
    if sub == heart.HEART_ETERNAL then return 25 end
    -- Filling red containers first lets a blended heart grant more soul HP.
    if sub == heart.HEART_BLENDED then return base+3, "Blended heart" end
    if sub == heart.HEART_SOUL or sub == heart.HEART_HALF_SOUL or sub == heart.HEART_BLACK then
        return base+1, "Shield"
    end
    return base+2, "Heal"
end

local locks = {
    [Pickup.PICKUP_LOCKEDCHEST]=true, [Pickup.PICKUP_OLDCHEST]=true,
    [Pickup.PICKUP_ETERNALCHEST]=true
}

local function spikes(v)
    return v == Pickup.PICKUP_SPIKEDCHEST or v == Pickup.PICKUP_MIMICCHEST
end

-- Do not cross a choice pedestal, a trade or a resource-consuming chest
-- on the way to a different goal. This also applies while dodging.
function Strategy.protect(item)
    local v = item.Variant
    if item.Price ~= 0 or item:IsShopItem() or (item.OptionsPickupIndex or 0) > 0 then return true end
    if v == Pickup.PICKUP_COLLECTIBLE then return item.SubType > 0 end
    if v==Pickup.PICKUP_TAROTCARD or v==Pickup.PICKUP_PILL or v==Pickup.PICKUP_TRINKET then return true end
    if v == Pickup.PICKUP_LIL_BATTERY then return item.SubType==BatterySubType.BATTERY_GOLDEN end
    if v == Pickup.PICKUP_HEART then return item.SubType == HeartSubType.HEART_BLENDED end
    return item.SubType ~= ChestSubType.CHEST_OPENED and (locks[v] or spikes(v)
        or v == Pickup.PICKUP_MEGACHEST or v == Pickup.PICKUP_HAUNTEDCHEST)
end

function Strategy.pickup(item, state)
    if not state then return end
    local player, v, sub = state.player, item.Variant, item.SubType
    local role=state.role
    if item.Price~=0 or item:IsShopItem() then
        if not state.autoUse or state.blind then return end
        if item.Price>0 and item.Price<=state.coins and (state.room==RoomKind.ROOM_SHOP or role.merchant) then
            if v==Pickup.PICKUP_HEART and state.critical and canTakeHeart(player,sub) then return 2,"Buy HP" end
            if v==Pickup.PICKUP_KEY and state.keys==0 and item.Price<=5 then return 18,"Buy key" end
            if v==Pickup.PICKUP_BOMB and state.bombs<=state.reserveBombs and item.Price<=5 then return 19,"Buy bomb" end
            if v==Pickup.PICKUP_GRAB_BAG and item.Price<=5 and state.coins-item.Price>=15 then return 34,"Buy sack" end
            if v==Pickup.PICKUP_COLLECTIBLE and not role.full and not role.craft then
                local cfg=Isaac.GetItemConfig():GetCollectible(sub)
                if cfg and cfg.Type~=ItemType.ITEM_ACTIVE and cfg.Quality+Effects.passiveValue(sub,state,cfg)>=3
                    and sub~=CollectibleType.COLLECTIBLE_DEAD_CAT then return 16,"Buy item" end
            end
        elseif state.room==RoomKind.ROOM_DEVIL and state.route=="Dark" and not role.fragile
            and not role.full and not role.craft and v==Pickup.PICKUP_COLLECTIBLE
            and (item.Price==-1 or item.Price==-2) then
            local cfg=Isaac.GetItemConfig():GetCollectible(sub)
            local cost=-item.Price*2
            if cfg and cfg.Type~=ItemType.ITEM_ACTIVE and cfg.Quality>=3 and role.maxRed>cost
                and Effects.passiveValue(sub,state,cfg)>=0
                and role.hp-cost>=5 and sub~=CollectibleType.COLLECTIBLE_DEAD_CAT then return 16,"Deal" end
        end
        return
    end
    if v==Pickup.PICKUP_COLLECTIBLE then
        local rank,label=Routes.item(sub,state)
        if label=="Skip photo" then return end
        if rank and not state.blind then return rank,label end
        if role.full then return end
        if role.craft and sub>0 and not state.blind then return 18,"Break down" end
    end
    if state.autoUse and not (state.blind and v==Pickup.PICKUP_COLLECTIBLE) then
        if v==Pickup.PICKUP_TRINKET then return Trinkets.pick(sub,state) end
        local rank,label=Supplies.pickup(v,sub,player,state)
        if rank then return rank,label end
    end
    if v == Pickup.PICKUP_HEART then
        if state.lowGate then return end
        if state.normalGate and canTakeHeart(player,sub) then return 0,"Heal for challenge" end
        if role.keeper or role.lost then return end
        if role.preserve and (sub==HeartSubType.HEART_FULL or sub==HeartSubType.HEART_HALF
            or sub==HeartSubType.HEART_DOUBLEPACK or sub==HeartSubType.HEART_SCARED) then return end
        if role.soulCharge and (sub==HeartSubType.HEART_SOUL or sub==HeartSubType.HEART_BLACK
            or sub==HeartSubType.HEART_HALF_SOUL) then return 23,"Soul charge" end
        return heartRank(state,sub)
    elseif v == Pickup.PICKUP_COLLECTIBLE then
        if sub <= 0 or state.blind then return end
        local C=CollectibleType
        -- Contact and damage-triggered effects matter during a breakout.
        if sub==C.COLLECTIBLE_DEAD_CAT and player:GetMaxHearts()>2 then return end
        if sub==C.COLLECTIBLE_CURSED_EYE and not player:HasCollectible(C.COLLECTIBLE_BLACK_CANDLE) then
            return
        end
        if sub==C.COLLECTIBLE_CURSE_OF_THE_TOWER and not player:HasCollectible(C.COLLECTIBLE_PYROMANIAC)
            and not player:HasCollectible(C.COLLECTIBLE_HOST_HAT) then return end
        local config = Isaac.GetItemConfig():GetCollectible(sub)
        if config and config.Type ~= ItemType.ITEM_ACTIVE then
            return 14-(config.Quality or 0)-Effects.passiveValue(sub,state,config), "Passive"
        end
    elseif v==Pickup.PICKUP_GRAB_BAG then
        if sub==SackSubType.SACK_BLACK then return 17,"Black sack" end
        return 19,"Sack"
    elseif v == Pickup.PICKUP_KEY then
        if sub == KeySubType.KEY_GOLDEN then
            if not state.golden then return 16, "Golden key" end
        elseif state.keys < 99 then
            return state.seekKey and 17 or 30, "Key"
        end
    elseif v == Pickup.PICKUP_COIN then
        if role.keeper and role.red<role.maxRed and sub~=CoinSubType.COIN_STICKYNICKEL then return 1,"Coin heal" end
        if sub ~= CoinSubType.COIN_STICKYNICKEL and player:GetNumCoins() < 99 then return 40 end
    elseif v == Pickup.PICKUP_BOMB then
        if (sub == BombSubType.BOMB_NORMAL or sub == BombSubType.BOMB_DOUBLEPACK
            or sub == BombSubType.BOMB_GOLDEN) and player:GetNumBombs() < 99 then return 40 end
    elseif v == Pickup.PICKUP_BIGCHEST and not Routes.exit("Chest",state) then return
    elseif v == Pickup.PICKUP_BIGCHEST or v == Pickup.PICKUP_TROPHY then
        return Strategy.finish, "Finish"
    elseif sub == ChestSubType.CHEST_CLOSED then
        if v==Pickup.PICKUP_REDCHEST and state.room==RoomKind.ROOM_CURSE and role.hp>=5 then
            return 52,"Red chest"
        end
        if v == Pickup.PICKUP_CHEST or v == Pickup.PICKUP_WOODENCHEST
            or (spikes(v) and state.flat) then return 50, "Chest" end
        if locks[v] then
            if state.freeChest then return 50, "Free unlock" end
            if state.spareKey then return 51, "Spare key" end
        end
    end
end

return Strategy
