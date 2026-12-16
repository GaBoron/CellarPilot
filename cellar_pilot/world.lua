local Nav = include("navigation")
local World = {}
local Grid, Collision = GridEntityType, GridCollisionClass
local Entity, Pickup, RoomKind = EntityType, PickupVariant, RoomType
local ranks = {
    [RoomKind.ROOM_TREASURE]=0, [RoomKind.ROOM_PLANETARIUM]=1,
    [RoomKind.ROOM_BOSS]=5, [RoomKind.ROOM_DEFAULT]=10,
    [RoomKind.ROOM_MINIBOSS]=12
}
local function point(v)
    return {x=v.X,y=v.Y}
end

local function body(e)
    local pos, vel = e.Position, e.Velocity
    return {x=pos.X, y=pos.Y, vx=vel.X, vy=vel.Y, size=e.Size}
end

function World.player(player)
    local p = body(player)
    p.speed = math.max(2.5, player.MoveSpeed*5.5)
    p.shot = math.max(5,player.ShotSpeed*10)
    p.range = math.max(85,math.min(175,player.TearRange*0.68))
    return p
end

local function grid(room, flying)
    local origin = room:GetGridPosition(0)
    local width = room:GetGridWidth()
    local map = {x=origin.X,y=origin.Y,width=width,cells={},solid={},exits={}}
    for i=0,room:GetGridSize()-1 do
        local pos = room:GetGridPosition(i)
        local collision = room:GetGridCollision(i)
        local entity = room:GetGridEntity(i)
        local kind = entity and entity:GetType()
        local spikes = kind == Grid.GRID_SPIKES or kind == Grid.GRID_SPIKES_ONOFF
        local wall = collision >= Collision.COLLISION_WALL
        map.solid[i] = collision >= Collision.COLLISION_OBJECT
        if not wall and kind ~= Grid.GRID_DOOR and room:IsPositionInRoom(pos, 8)
            and (flying or (collision == Collision.COLLISION_NONE and not spikes)) then
            map.cells[i] = point(pos)
            if kind == Grid.GRID_TRAPDOOR and room:GetType() == RoomKind.ROOM_BOSS then
                local exit = point(pos)
                exit.label, exit.key, exit.rank = "Descend", "exit"..i, 8
                map.exits[#map.exits+1] = exit
            end
        end
    end
    return map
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

local function value(item, player)
    local v, sub = item.Variant, item.SubType
    if item.Price ~= 0 or item:IsShopItem() then return nil end
    if v == Pickup.PICKUP_COLLECTIBLE and sub > 0 then
        local config = Isaac.GetItemConfig():GetCollectible(sub)
        if config and config.Type ~= ItemType.ITEM_ACTIVE then return 1 end
    elseif v == Pickup.PICKUP_HEART and canTakeHeart(player,sub) then return 2
    elseif v == Pickup.PICKUP_KEY and player:GetNumKeys() < 99 then return 3
    elseif v == Pickup.PICKUP_COIN and sub ~= CoinSubType.COIN_STICKYNICKEL
        and player:GetNumCoins() < 99 then return 4
    elseif v == Pickup.PICKUP_BOMB and (sub == BombSubType.BOMB_NORMAL
        or sub == BombSubType.BOMB_DOUBLEPACK or sub == BombSubType.BOMB_GOLDEN)
        and player:GetNumBombs() < 99 then return 4
    elseif v == Pickup.PICKUP_CHEST and sub ~= 0 then return 5
    elseif v == Pickup.PICKUP_BIGCHEST or v == Pickup.PICKUP_TROPHY then return 8 end
end

local function doors(room, level)
    local result = {}
    for slot=0,7 do
        local door = room:GetDoor(slot)
        if door then
            local kind, id = door.TargetRoomType, door.TargetRoomIndex
            local rank = ranks[kind]
            local locked = (kind == RoomKind.ROOM_TREASURE or kind == RoomKind.ROOM_PLANETARIUM)
                and not door:IsOpen() and door:IsLocked()
            if rank and id >= 0 and (door:IsOpen() or locked) then
                local desc = level:GetRoomByIdx(id)
                if desc and desc.SafeGridIndex >= 0 then id = desc.SafeGridIndex end
                local pos = door.Position
                local d = slot % 4
                local dx = d == 0 and -1 or d == 2 and 1 or 0
                local dy = d == 1 and -1 or d == 3 and 1 or 0
                result[#result+1] = {
                    id=id, key="door"..slot, rank=rank, label=kind == RoomKind.ROOM_BOSS
                        and "Boss" or (rank <= 1 and "Treasure" or "Explore"),
                    x=pos.X-40*dx, y=pos.Y-40*dy, dx=dx, dy=dy, locked=locked
                }
            end
        end
    end
    return result
end

local function link(map)
    for i, cell in pairs(map.cells) do
        cell.links = {}
        for _, j in ipairs({i-1,i+1,i-map.width,i+map.width}) do
            local other = map.cells[j]
            if other and math.abs(other.x-cell.x) <= 40 then
                cell.links[#cell.links+1] = j
            end
        end
    end
end

function World.scan(room, level, player)
    local flying = player.CanFly
    local map = grid(room,flying)
    local enemies, threats, goals = {}, {}, {}
    local clear = room:IsClear()
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        local kind, variant = e.Type, e.Variant
        if kind == Entity.ENTITY_PICKUP then
            local item = e:ToPickup()
            local rank = clear and value(item,player)
            if rank then
                local goal = point(e.Position)
                goal.rank, goal.key = rank, "item"..e.InitSeed
                goal.collect = rank < 8
                goal.label = goal.collect and "Collect" or "Finish"
                goals[#goals+1] = goal
            elseif item.Price ~= 0 or item:IsShopItem() or variant == Pickup.PICKUP_COLLECTIBLE then
                map.cells[Nav.index(map,e.Position.X,e.Position.Y)] = nil
            end
        elseif kind == Entity.ENTITY_PROJECTILE or kind == Entity.ENTITY_BOMB then
            local b = body(e)
            b.buffer, b.weight = 10, 1.2
            if kind == Entity.ENTITY_BOMB then
                b.size, b.buffer, b.weight = 78, 20, 0.3
            end
            threats[#threats+1] = b
        elseif kind == Entity.ENTITY_FIREPLACE or (kind == Entity.ENTITY_EFFECT and not flying
            and variant >= EffectVariant.CREEP_RED and variant <= EffectVariant.CREEP_BLACK) then
            local b = body(e)
            b.buffer, b.weight = 14, 0.6
            threats[#threats+1] = b
            map.cells[Nav.index(map,b.x,b.y)] = nil
        elseif e:IsActiveEnemy(false) and not e:HasEntityFlags(EntityFlag.FLAG_FRIENDLY) then
            local b = body(e)
            b.vulnerable, b.hp = e:IsVulnerableEnemy(), e.HitPoints
            b.buffer, b.weight = 47, 0.19
            enemies[#enemies+1], threats[#threats+1] = b, b
        end
    end
    link(map)
    for _, exit in ipairs(map.exits) do goals[#goals+1] = exit end
    return map, enemies, threats, goals, clear and doors(room,level) or {}
end

return World
