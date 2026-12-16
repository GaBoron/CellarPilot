-- Mechanics and policy are separate: the inventory describes what can be
-- opened, while the decisions below determine what is worth spending.
local Strategy = {finish=100}
local Supplies = include("supplies")
local Effects = include("effects")
local Pickup, RoomKind = PickupVariant, RoomType

Strategy.rooms = {
    [RoomKind.ROOM_PLANETARIUM]="Planetarium",
    [RoomKind.ROOM_TREASURE]="Treasure",
    [RoomKind.ROOM_BOSS]="Boss",
    [RoomKind.ROOM_DEFAULT]="Explore",
    [RoomKind.ROOM_MINIBOSS]="Miniboss"
}

function Strategy.inventory(player, level)
    local keys = player:GetNumKeys()
    local clip = player:GetTrinketMultiplier(TrinketType.TRINKET_PAPER_CLIP)
    local golden = player:HasGoldenKey()
    local coinsOnly = player:HasCollectible(CollectibleType.COLLECTIBLE_PAY_TO_PLAY)
    local freeDoor = REPENTANCE_PLUS and clip >= 3 and not coinsOnly
    return {
        player=player, keys=keys, golden=golden,
        critical=player:GetHearts()+player:GetSoulHearts() <= 2,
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
    if kind == RoomKind.ROOM_PLANETARIUM then return 1 end
    if kind == RoomKind.ROOM_TREASURE then return 2 end
    if kind == RoomKind.ROOM_DEFAULT and needsKey and not state.critical then return 3 end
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
    if v == Pickup.PICKUP_TAROTCARD or v == Pickup.PICKUP_PILL then return true end
    if v == Pickup.PICKUP_LIL_BATTERY then return item.SubType==BatterySubType.BATTERY_GOLDEN end
    if v == Pickup.PICKUP_HEART then return item.SubType == HeartSubType.HEART_BLENDED end
    return item.SubType ~= ChestSubType.CHEST_OPENED and (locks[v] or spikes(v)
        or v == Pickup.PICKUP_MEGACHEST or v == Pickup.PICKUP_HAUNTEDCHEST)
end

function Strategy.pickup(item, state)
    if not state or item.Price ~= 0 or item:IsShopItem() then return end
    local player, v, sub = state.player, item.Variant, item.SubType
    if state.autoUse and not (state.blind and v==Pickup.PICKUP_COLLECTIBLE) then
        local rank,label=Supplies.pickup(v,sub,player)
        if rank then return rank,label end
    end
    if v == Pickup.PICKUP_HEART then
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
            return 14-(config.Quality or 0)-Effects.passiveValue(sub,player), "Passive"
        end
    elseif v == Pickup.PICKUP_KEY then
        if sub == KeySubType.KEY_GOLDEN then
            if not state.golden then return 16, "Golden key" end
        elseif state.keys < 99 then
            return state.seekKey and 17 or 30, "Key"
        end
    elseif v == Pickup.PICKUP_COIN then
        if sub ~= CoinSubType.COIN_STICKYNICKEL and player:GetNumCoins() < 99 then return 40 end
    elseif v == Pickup.PICKUP_BOMB then
        if (sub == BombSubType.BOMB_NORMAL or sub == BombSubType.BOMB_DOUBLEPACK
            or sub == BombSubType.BOMB_GOLDEN) and player:GetNumBombs() < 99 then return 40 end
    elseif v == Pickup.PICKUP_BIGCHEST or v == Pickup.PICKUP_TROPHY then
        return Strategy.finish, "Finish"
    elseif sub == ChestSubType.CHEST_CLOSED then
        if v == Pickup.PICKUP_CHEST or v == Pickup.PICKUP_WOODENCHEST
            or (spikes(v) and state.flat) then return 50, "Chest" end
        if locks[v] then
            if state.freeChest then return 50, "Free unlock" end
            if state.spareKey then return 51, "Spare key" end
        end
    end
end

return Strategy
