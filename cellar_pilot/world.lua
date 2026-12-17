local Nav = include("navigation")
local Strategy = include("strategy")
local Character = include("character")
local Routes = include("routes")
local Opportunities=include("opportunities")
local Obstacles=include("obstacles")
local Gates=include("gates")
local Charge=include("charge")
local World = {}
local Grid, Collision = GridEntityType, GridCollisionClass
local Entity, RoomKind = EntityType, RoomType
local function point(v)
    return {x=v.X,y=v.Y}
end

local function body(e)
    local pos, vel = e.Position, e.Velocity
    return {x=pos.X, y=pos.Y, vx=vel.X, vy=vel.Y, size=e.Size}
end

local function impact(map,e,b)
    local shot=e:ToProjectile()
    if not shot or not (shot:HasProjectileFlags(ProjectileFlags.EXPLODE)
        or e.Variant==ProjectileVariant.PROJECTILE_PUKE) then return end
    local h,v=shot.Height,shot.FallingSpeed
    local ghost=shot:HasProjectileFlags(ProjectileFlags.GHOST)
    for t=1,45 do
        local x,y=b.x+t*b.vx,b.y+t*b.vy
        v=v+shot.FallingAccel
        h=h+v
        if h>=0 or (not ghost and map.solid[Nav.index(map,x,y)]) then
            b.impact={x=x,y=y,time=t}
            map.blasts[#map.blasts+1]=b.impact
            return
        end
    end
end

function World.player(player)
    local p = body(player)
    p.speed = math.max(2, player.MoveSpeed*4.2)
    p.shot = math.max(5,player.ShotSpeed*10)
    p.range = math.max(85,math.min(175,player.TearRange*0.68))
    p.reach = player.TearRange
    p.player=player
    p.normal=player:HasWeaponType(WeaponType.WEAPON_TEARS)
    p.immune = player:GetDamageCooldown()
    p.shield = player:HasInvincibility() and p.immune==0
    p.role=Character.read(player)
    p.spectral=p.role.lost or (player.TearFlags and
        (player.TearFlags & TearFlags.TEAR_SPECTRAL)==TearFlags.TEAR_SPECTRAL)
    p.hp,p.canTrade=p.role.hp,p.role.canTrade
    if p.role.id==PlayerType.PLAYER_THEFORGOTTEN then p.range,p.reach=70,85 end
    Charge.profile(p,player)
    return p
end

local function addExit(map,state,pos,kind,key)
    if not state then return end
    if Routes.exit(kind,state) then
        local exit=point(pos)
        exit.label,exit.key,exit.protect=kind,key,true
        exit.rank=kind=="Void" and 90 or kind=="Light" and 95 or Strategy.finish
        map.exits[#map.exits+1]=exit
    else
        map.cells[Nav.index(map,pos.X,pos.Y)]=nil
    end
end

-- Cache only immutable geometry for the current room. Every update still
-- reads collisions, entity states, destructibles and protected pickups.
local function geometry(room,level,floor)
    local origin = room:GetGridPosition(0)
    local width,size=room:GetGridWidth(),room:GetGridSize()
    local id,shape=Routes.current(level),room:GetRoomShape()
    local g=floor.geometry
    if g and g.id==id and g.width==width and g.size==size and g.shape==shape
        and g.x==origin.X and g.y==origin.Y then return g end
    g={id=id,shape=shape,x=origin.X,y=origin.Y,width=width,size=size}
    for i=0,size-1 do
        local pos=room:GetGridPosition(i)
        local cell={X=pos.X,Y=pos.Y,x=pos.X,y=pos.Y,inside=room:IsPositionInRoom(pos,8)}
        -- Nav.reachable checks the live walkable set before visiting a neighbor.
        cell.links={i-1,i+1,i-width,i+width}
        if i%width==0 then cell.links={i+1,i-width,i+width}
        elseif i%width==width-1 then cell.links={i-1,i-width,i+width} end
        g[i]=cell
    end
    floor.geometry=g
    return g
end

local function grid(room, flying,state,goals,g)
    local sacrifice=room:GetType()==RoomKind.ROOM_SACRIFICE
    local lowered,solved
    local map = {x=g.x,y=g.y,width=g.width,cells={},solid={},exits={},plates={},
        walls={},blocks={},bystanders={},spikes={},blasts={},bombs={},tnt={}}
    for i=0,g.size-1 do
        local pos = g[i]
        local collision = room:GetGridCollision(i)
        local entity = room:GetGridEntity(i)
        local kind = entity and entity:GetType()
        local spikes = kind == Grid.GRID_SPIKES or kind == Grid.GRID_SPIKES_ONOFF
        if spikes and state and entity.State==1 and not sacrifice and pos.inside
            and collision==Collision.COLLISION_NONE then
            lowered=lowered or {}
            lowered[i]=pos
        end
        if kind==Grid.GRID_SPIKES then map.spikes[i]=true end
        if kind==Grid.GRID_SPIKES_ONOFF and not flying and not state and pos.inside
            and collision==Collision.COLLISION_NONE and not sacrifice then
            map.pulses=map.pulses or {}
            map.pulses[i]={cell=pos,down=entity.State==1}
        end
        local wall = collision >= Collision.COLLISION_WALL
        map.walls[i]=wall
        if kind==Grid.GRID_TNT and collision>=Collision.COLLISION_OBJECT then
            map.tnt[#map.tnt+1]=point(pos)
        end
        local mushroom=kind==Grid.GRID_ROCK_ALT and entity.State~=2
        map.solid[i] = collision >= Collision.COLLISION_OBJECT or mushroom
        if not wall and kind ~= Grid.GRID_DOOR and pos.inside and not (spikes and sacrifice)
            and (flying or (collision == Collision.COLLISION_NONE and not spikes and not mushroom)) then
            map.cells[i] = pos
            if kind == Grid.GRID_TRAPDOOR then
                addExit(map,state,pos,entity:GetVariant()==1 and "Void" or "Descend","exit"..i)
            end
        end
        if kind==Grid.GRID_PRESSURE_PLATE and entity:GetVariant()==0 then
            if not state and entity.State==0 then map.plates[i]=map.cells[i] end
            if state and entity.State==3 then solved=true end
        elseif kind and state then
            Opportunities.grid(state,map,goals,i,pos,kind,entity:GetVariant(),entity.State,entity.VarData)
            Obstacles.grid(map,i,pos,kind,entity:GetVariant(),collision)
        end
    end
    if solved and lowered then
        for i,pos in pairs(lowered) do map.cells[i],map.spikes[i]=pos,nil end
    end
    return map
end

local function doors(room, level, state)
    local result = {}
    for slot=0,7 do
        local door = room:GetDoor(slot)
        if door then
            local kind, id = door.TargetRoomType, door.TargetRoomIndex
            local branch=Routes.special(id,kind)
            local label = branch or Strategy.rooms[kind]
            local coinDoor=kind==RoomKind.ROOM_ARCADE and not door:IsOpen()
            if kind==RoomKind.ROOM_DEVIL and door:IsOpen() and state.room==RoomKind.ROOM_BOSS then
                state.progress.floor.devilOffered=true
            end
            local locked = (kind == RoomKind.ROOM_TREASURE or kind == RoomKind.ROOM_PLANETARIUM)
                and not door:IsOpen() and door:IsLocked()
            if kind==RoomKind.ROOM_SHOP or kind==RoomKind.ROOM_LIBRARY or kind==RoomKind.ROOM_CHEST
                or (branch=="Alt" and (state.gate=="water" or (state.route=="Auto" and state.stage<=2))) then
                locked=not door:IsOpen() and door:IsLocked()
            end
            local photo=branch=="Alt" and state.route=="Beast" and state.photo and state.stage==6
            local mirror=branch=="Mirror" and state.crossMirror
            -- The mirrored treasure room costs no key, including when its
            -- normal counterpart was skipped. Do not unlock other doors.
            if state.mirror and kind==RoomKind.ROOM_TREASURE and locked then
                mirror,locked=true,false
            end
            local toll=branch=="Alt" and state.gate=="mausoleum" and state.autoUse
                and state.fragment2 and not state.role.fragile and state.role.hp>=10
            if label and id~=GridRooms.NO_ROOM_IDX and (door:IsOpen() or locked or photo or mirror or toll
                or (coinDoor and state.autoUse and state.coins>0)) then
                local desc = id>=0 and level:GetRoomByIdx(id)
                if desc and desc.SafeGridIndex >= 0 then id = desc.SafeGridIndex end
                local red=desc and ((desc.Flags or 0) & RoomDescriptor.FLAG_RED_ROOM)~=0
                local pos = door.Position
                local d = slot % 4
                local dx = d == 0 and -1 or d == 2 and 1 or 0
                local dy = d == 1 and -1 or d == 3 and 1 or 0
                result[#result+1] = {
                    id=id, key="door"..slot, kind=kind, label=label,branch=branch,red=red,coinDoor=coinDoor,
                    side=state.room==RoomKind.ROOM_SECRET,from=state.index,
                    x=pos.X-40*dx, y=pos.Y-40*dy, dx=dx, dy=dy, locked=locked
                }
            end
        end
    end
    return result
end

local function link(map,diagonal)
    for i, cell in pairs(map.cells) do
        cell = {x=cell.x,y=cell.y,links={}}
        map.cells[i]=cell
        for _, j in ipairs({i-1,i+1,i-map.width,i+map.width}) do
            local other = map.cells[j]
            if other and math.abs(other.x-cell.x) <= 40 then
                cell.links[#cell.links+1] = j
            end
        end
        if diagonal then
            for _,dx in ipairs({-1,1}) do
                for _,dy in ipairs({-map.width,map.width}) do
                    local j=i+dx+dy
                    if map.spikes[i+dx] and map.spikes[i+dy] and map.cells[j] then
                        cell.links[#cell.links+1]=j
                    end
                end
            end
        end
    end
end

-- Some non-blocking enemies can survive behind cover indefinitely.
-- Give each ambusher time to take damage before allowing an open exit.
local function ambush(enemies,fight,frame)
    local previous=fight.ambushers or {}
    local current={}
    local engage=false
    for _,enemy in ipairs(enemies) do
        if enemy.kind~=Entity.ENTITY_DARK_ESAU and (enemy.vulnerable or enemy.fixed) then
            local record=previous[enemy.id]
            if not record or enemy.hp<record.hp then record={hp=enemy.hp,since=frame} end
            current[enemy.id]=record
            if frame-record.since<240 then engage=true end
        end
    end
    fight.ambushers=current
    return engage
end

function World.scan(room, level, player, autoUse, p, route, progress,fight,frame)
    local flying = p.flying or player.CanFly
    local enemies, threats, goals = {}, {}, {}
    local clear = room:IsClear()
    local state = clear and Strategy.inventory(player,level,p.role)
    local entities=Isaac.GetRoomEntities()
    if state then
        state.autoUse,state.pedestals=autoUse,{}
        Routes.plan(state,level,room,route,progress)
        Gates.scan(state,level,room,entities)
        if state.room==RoomKind.ROOM_DEVIL then progress.devilVisited=true end
        if state.room==RoomKind.ROOM_ANGEL then progress.angelVisited=true end
        if state.room==RoomKind.ROOM_BOSS then progress.floor.bossCleared=true end
    end
    local map = grid(room,flying,state,goals,geometry(room,level,progress.floor))
    map.spectral=p.spectral
    map.cover=p.spectral and map.walls or map.solid
    for _, e in ipairs(entities) do
        local kind, variant = e.Type, e.Variant
        if kind==Entity.ENTITY_EFFECT and variant==EffectVariant.HEAVEN_LIGHT_DOOR then
            addExit(map,state,e.Position,"Light","light"..e.InitSeed)
        elseif kind==Entity.ENTITY_FAMILIAR then
            p.familiar=true
        elseif kind == Entity.ENTITY_PICKUP then
            local item = e:ToPickup()
            if state and variant==PickupVariant.PICKUP_BOMBCHEST and item.SubType==ChestSubType.CHEST_CLOSED
                and item.Price==0 and not item:IsShopItem() and (item.OptionsPickupIndex or 0)==0 then
                Obstacles.entity(map,item,"stoneChest")
            end
            if state and variant==PickupVariant.PICKUP_COLLECTIBLE and item.SubType>0 then
                state.pedestals[#state.pedestals+1]=item
            elseif state then
                state.loose=true
            end
            local rank, label = Strategy.pickup(item,state)
            if rank then
                local goal = point(e.Position)
                goal.rank, goal.key = rank, "item"..e.InitSeed
                goal.variant,goal.sub=variant,item.SubType
                goal.collect = rank < Strategy.finish
                goal.protect = Strategy.protect(item)
                goal.label = label or "Collect"
                goals[#goals+1] = goal
            elseif Strategy.protect(item) or variant==PickupVariant.PICKUP_BIGCHEST
                or ((p.role.preserve or (state and state.lowGate)) and variant==PickupVariant.PICKUP_HEART) then
                map.cells[Nav.index(map,e.Position.X,e.Position.Y)] = nil
            end
        elseif kind==Entity.ENTITY_CONSTANT_STONE_SHOOTER or kind==Entity.ENTITY_STONEHEAD
            or kind==Entity.ENTITY_BRIMSTONE_HEAD or kind==Entity.ENTITY_STONE_EYE then
            -- Solid turret bodies cannot be cleared with tears. Their
            -- projectiles are still tracked independently of the shooter.
            map.cells[Nav.index(map,e.Position.X,e.Position.Y)]=nil
        elseif kind==Entity.ENTITY_WALL_HUGGER or kind==Entity.ENTITY_POKY then
            if (e.CollisionDamage or 1)>0 and not e:HasEntityFlags(EntityFlag.FLAG_FRIENDLY) then
                local b=body(e)
                b.buffer,b.weight=18,0.9
                threats[#threats+1]=b
                if kind==Entity.ENTITY_WALL_HUGGER then map.patrol=true end
            end
        elseif kind==Entity.ENTITY_MOVABLE_TNT then
            map.tnt[#map.tnt+1]=point(e.Position)
            map.cells[Nav.index(map,e.Position.X,e.Position.Y)]=nil
        elseif kind==Entity.ENTITY_SLOT then
            map.bystanders[#map.bystanders+1]=e
            Opportunities.machine(state,map,goals,e)
        elseif kind==Entity.ENTITY_SHOPKEEPER then
            Obstacles.entity(map,e,"keeper")
        elseif kind==Entity.ENTITY_FIREPLACE and e.HitPoints and e.HitPoints<=1 then
            -- Extinguished fireplaces remain as entities.
        elseif kind==Entity.ENTITY_TEAR and p.normal and e.SpawnerType==Entity.ENTITY_PLAYER then
            local tear=body(e)
            tear.damage=e.CollisionDamage
            p.tears=p.tears or {}
            p.tears[#p.tears+1]=tear
        elseif kind==Entity.ENTITY_PROJECTILE and e:ToProjectile():HasProjectileFlags(ProjectileFlags.CANT_HIT_PLAYER) then
            -- A reflected projectile can no longer hit this player.
        elseif kind == Entity.ENTITY_PROJECTILE or kind == Entity.ENTITY_BOMB then
            local b = body(e)
            b.projectile=kind==Entity.ENTITY_PROJECTILE
            if b.projectile then impact(map,e,b) end
            if b.projectile and (b.x-p.x)^2+(b.y-p.y)^2<(25+12*(p.speed+math.sqrt(b.vx*b.vx+b.vy*b.vy)))^2 then
                p.incoming=true
            end
            if b.projectile then p.bullets=(p.bullets or 0)+1 end
            b.buffer, b.weight = 10, 1.2
            if kind == Entity.ENTITY_BOMB then
                b.size, b.buffer, b.weight = 78, 20, 0.3
                b.id=e.InitSeed or GetPtrHash(e)
                map.bombs[#map.bombs+1]=b
                if (b.x-p.x)^2+(b.y-p.y)^2<140^2 then map.nearBomb=true end
            end
            threats[#threats+1] = b
        elseif kind==Entity.ENTITY_FIREPLACE and variant==4 and state and Routes.touchWhiteFire(state) then
            local goal=point(e.Position)
            goal.rank,goal.key,goal.label,goal.collect=48,"whiteFire","White fire",true
            goals[#goals+1]=goal
        elseif kind==Entity.ENTITY_FIREPLACE and variant==4 and state and (state.lost or state.crossMirror) then
            -- Leaving the white fire as a ghost is safe.
        elseif kind == Entity.ENTITY_FIREPLACE or (kind == Entity.ENTITY_EFFECT and not flying
            and variant >= EffectVariant.CREEP_RED and variant <= EffectVariant.CREEP_BLACK) then
            local b = body(e)
            b.buffer, b.weight = 14, 0.6
            threats[#threats+1] = b
            map.cells[Nav.index(map,b.x,b.y)] = nil
            if kind==Entity.ENTITY_FIREPLACE and variant<=3 then Obstacles.entity(map,e,"fire") end
        elseif e:IsActiveEnemy(false) and not e:HasEntityFlags(EntityFlag.FLAG_FRIENDLY) then
            if kind==Entity.ENTITY_DARK_ESAU then map.pursued=true end
            local b = body(e)
            b.vulnerable, b.hp = e:IsVulnerableEnemy(), e.HitPoints
            b.kind,b.boss,b.variant = kind,e:IsBoss(),variant
            b.harmless=e.CollisionDamage==0
            if b.boss and e.GetSprite then
                local sprite=e:GetSprite()
                b.animation,b.animFrame=sprite:GetAnimation(),sprite:GetFrame()
                local npc=e.ToNPC and e:ToNPC()
                b.state=npc and npc.State
            end
            b.buffer, b.weight = 47, 0.19
            enemies[#enemies+1]=b
            -- A nest spawns threats but does no contact damage itself.
            b.nest=kind==Entity.ENTITY_NEST
            b.host=kind==Entity.ENTITY_HOST
            if b.host and e.GetSprite then
                local sprite=e:GetSprite()
                if sprite:GetAnimation()=="Shoot" then b.windup=sprite:GetFrame() end
            end
            b.fixed=b.nest or kind==Entity.ENTITY_MUSHROOM or b.host
            b.id=e.InitSeed or GetPtrHash(e)
            if kind==Entity.ENTITY_MUSHROOM then b.buffer=6 end
            if not b.nest and (not b.host or b.vulnerable or b.variant~=0)
                and not (kind==Entity.ENTITY_GEMINI and variant==20) then
                threats[#threats+1]=b
            end
        end
    end
    if #map.tnt>0 and not p.shield and p.immune<12
        and not player:HasCollectible(CollectibleType.COLLECTIBLE_HOST_HAT)
        and not player:HasCollectible(CollectibleType.COLLECTIBLE_PYROMANIAC) then
        for _,barrel in ipairs(map.tnt) do
            if (p.x-barrel.x)^2+(p.y-barrel.y)^2<118^2 then
                p.barrels=map.tnt
                if not clear and (not next(map.plates) or #enemies>0 or p.incoming) then
                    threats[#threats+1]={x=barrel.x,y=barrel.y,vx=0,vy=0,size=18,buffer=82,weight=0.04}
                end
            end
        end
    end
    Routes.observe(progress,room,level,enemies)
    -- Opening a chest or paying a machine can spawn enemies without
    -- changing the room's clear flag. Suspend looting and navigation
    -- until they die. Permanent pursuers still allow travel.
    if state and #enemies>0 then
        if ambush(enemies,fight,frame) then return map,enemies,threats,{},{} end
    else
        fight.ambushers=nil
    end
    Opportunities.room(state,room,level,goals,map)
    local diagonal=state and autoUse and not flying and not state.role.fragile and state.role.hp>=4
        and state.room~=RoomKind.ROOM_SACRIFICE and not state.lowGate and #threats==0
        and p.speed<=7.5 and next(map.spikes)
    -- Patrol costs depend on the actual degree. Sacrifice can add a cell.
    if diagonal or map.patrol or (state and state.room==RoomKind.ROOM_SACRIFICE) then
        link(map,diagonal)
    end
    for _, exit in ipairs(map.exits) do goals[#goals+1] = exit end
    return map, enemies, threats, goals, clear and doors(room,level,state) or {}, state
end

return World
