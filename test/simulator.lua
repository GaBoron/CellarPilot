-- Minimal host for the actual mod callbacks. Positions are world pixels.
local api, cb, game, room, level = {}, {}, {}, {}, {}
game.TimeCounter=0
local player, entities, rocks, tick, hotkey, paused, count, clear, status, door, exit
local roomId, connections, keys
local function vec(x,y) return {X=x,Y=y} end
Vector=vec
local function distance(a,b)
    return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2)
end
local function entity(kind,x,y,size)
    local e = {Type=kind,Position=vec(x,y),Velocity=vec(0,0),Size=size,Variant=0}
    function e:IsActiveEnemy() return self.Type==10 or self.Type==EntityType.ENTITY_NEST
        or self.Type==EntityType.ENTITY_SPIDER or self.Type==EntityType.ENTITY_MUSHROOM end
    function e:IsVulnerableEnemy() return true end
    function e:IsBoss() return self.boss==true end
    function e:HasEntityFlags() return false end
    function e:ToProjectile() return self end
    function e:HasProjectileFlags(flag) return ((self.ProjectileFlags or 0) & flag)~=0 end
    return e
end
function Game() return game end
function GetPtrHash(e) return e end
local loaded={}
function include(name)
    if not loaded[name] then loaded[name]=dofile(modroot.."/"..name..".lua") end
    return loaded[name]
end
function RegisterMod()
    return {
        AddCallback=function(_,id,f) cb[id]=f end,
        AddPriorityCallback=function(_,id,_,f) cb[id]=f end
    }
end
Isaac = {
    DebugString=function(msg) if msg:find(".lua:",1,true) then error(msg) end end,
    GetPlayer=function() return player end,
    GetRoomEntities=function() return entities end,
    GetScreenHeight=function() return 300 end,
    RenderText=function(s) status=s end
}
Input = {IsButtonTriggered=function(k) return hotkey==k end}
function game:GetRoom() return room end
function game:GetLevel() return level end
function game:GetStateFlag() return false end
function game:IsGreedMode() return self.greed or false end
function game:GetNumPlayers() return count end
function game:GetFrameCount() return tick end
function game:IsPaused() return paused end
function level:GetCurrentRoomDesc() return {SafeGridIndex=roomId} end
function level:GetCurrentRoomIndex() return roomId end
function level:GetStageType() return StageType.STAGETYPE_ORIGINAL end
function level:GetCurses() return 0 end
function level:GetStateFlag() return false end
function level:GetStage() return 1 end
function level:GetRoomByIdx(i) return {SafeGridIndex=i} end
function room:GetRoomShape() return RoomShape.ROOMSHAPE_1x1 end
function room:IsDoorSlotAllowed(slot) return slot<4 end
function room:IsMirrorWorld() return false end
function room:GetDoorSlotPosition(slot)
    return ({vec(0,160),vec(280,0),vec(560,160),vec(280,320)})[slot+1]
end
function room:GetGridWidth() return 15 end
function room:GetGridSize() return 135 end
function room:GetGridPosition(i) return vec(i%15*40,math.floor(i/15)*40) end
function room:IsPositionInRoom(p) return p.X>=20 and p.X<540 and p.Y>=20 and p.Y<300 end
function room:GetGridCollision(i)
    if not self:IsPositionInRoom(self:GetGridPosition(i)) then return 4 end
    if rocks[i]=="pit" then return GridCollisionClass.COLLISION_PIT end
    return rocks[i] and 3 or 0
end
function room:GetGridEntity(i)
    if rocks[i]=="mushroom" then
        return {GetType=function() return GridEntityType.GRID_ROCK_ALT end,State=0}
    end
    if exit and i==67 then
        return {GetType=function() return GridEntityType.GRID_TRAPDOOR end,GetVariant=function() return 0 end}
    end
end
function room:IsClear() return clear end
function room:GetType() return exit and RoomType.ROOM_BOSS or RoomType.ROOM_DEFAULT end
function room:GetDoor(slot)
    if connections then return connections[roomId][slot] end
    if door and slot==2 then
        return {Position=vec(560,160),TargetRoomType=1,TargetRoomIndex=2,IsOpen=function() return true end}
    end
end
include("main")
local C, A = ModCallbacks, ButtonAction
local function init()
    tick,hotkey,paused,count,clear,status,door,exit = 0,nil,false,1,false,"",false,false
    entities, rocks = {}, {}
    roomId,connections,keys=1,nil,0
    player = entity(1,80,160,10)
    player.ControlsEnabled,player.MoveSpeed,player.ShotSpeed,player.TearRange=true,1,1,260
    function player:IsDead() return false end
    function player:HasWeaponType() return false end
    function player:GetNumCoins() return 0 end
    function player:GetCollectibleCount() return self.items or 0 end
    function player:GetNumKeys() return keys end
    function player:HasGoldenKey() return false end
    function player:HasGoldenBomb() return false end
    function player:GetEffects()
        return {HasNullEffect=function() return self.ghost==true end}
    end
    function player:GetTrinketMultiplier() return 0 end
    function player:GetMaxTrinkets() return 1 end
    function player:GetTrinket() return self.trinket or 0 end
    function player:HasTrinket() return false end
    function player:HasCollectible() return false end
    player.health=6
    player.Damage=3.5
    function player:GetNumBombs() return 2 end
    function player:CanPickBlackHearts() return true end
    function player:CanPickSoulHearts() return true end
    function player:GetHearts() return self.health end
    function player:GetSoulHearts() return 0 end
    function player:GetDamageCooldown() return math.max(0,(self.safeUntil or 0)-tick) end
    function player:HasInvincibility() return self.shield == true end
    function player:GetPlayerType() return PlayerType.PLAYER_ISAAC end
    function player:GetMaxHearts() return 6 end
    function player:GetCard() return self.card or 0 end
    function player:GetPill() return self.pill or 0 end
    function player:GetActiveItem(slot)
        if slot==ActiveSlot.SLOT_POCKET then return self.pocket or 0 end
        return slot==0 and self.active or 0
    end
    function player:NeedsCharge(slot)
        if slot==ActiveSlot.SLOT_POCKET then return not self.pocketCharged end
        return not self.charged
    end
    cb[C.MC_POST_GAME_STARTED]()
end
local function step(key)
    tick,hotkey=tick+1,key
    cb[C.MC_POST_UPDATE]()
    cb[C.MC_POST_RENDER]()
end
local function input(a,who,hook)
    return cb[C.MC_INPUT_ACTION](nil,who or player,hook or InputHook.GET_ACTION_VALUE,a)
end
function api.check()
    init()
    step()
    assert(input(0)==nil)
    step(Keyboard.KEY_F8)
    assert(input(0)==0 and input(A.ACTION_BOMB)==nil and input(0,{})==nil)
    paused=true
    assert(input(0)==nil)
    paused=false
    player.ControlsEnabled=false
    step()
    assert(input(A.ACTION_LEFT)==nil)
    player.ControlsEnabled=true
    door,clear=true,true
    step(Keyboard.KEY_F7)
    assert(input(A.ACTION_RIGHT)==nil)
    -- Fight hands back movement after a clear but must retake control
    -- when a new enemy appears without locking the doors.
    local spider=entity(EntityType.ENTITY_SPIDER,210,160,8)
    spider.HitPoints=6
    entities={spider}
    step()
    assert(input(A.ACTION_SHOOTRIGHT)==1)
    entities={}
    step()
    assert(input(A.ACTION_RIGHT)==nil)
    clear=false
    local enemy=entity(10,300,160,12)
    enemy.HitPoints=5
    entities={enemy}
    step()
    assert(input(A.ACTION_SHOOTRIGHT,player,InputHook.IS_ACTION_TRIGGERED)==true)
    step()
    assert(input(A.ACTION_SHOOTRIGHT,player,InputHook.IS_ACTION_TRIGGERED)==false)
    assert(input(A.ACTION_SHOOTRIGHT,player,InputHook.IS_ACTION_PRESSED)==true)
    cb[C.MC_POST_NEW_LEVEL]()
    assert(input(A.ACTION_SHOOTRIGHT)==nil)
    player.MaxFireDelay=9
    function player:HasWeaponType(kind) return kind==WeaponType.WEAPON_BRIMSTONE end
    for _=1,32 do
        step()
        assert(input(A.ACTION_SHOOTRIGHT)==1)
    end
    step()
    assert(input(A.ACTION_SHOOTRIGHT)==0)
    step()
    assert(input(A.ACTION_SHOOTRIGHT)==0)
    step()
    assert(input(A.ACTION_SHOOTRIGHT)==1)
    door,clear=false,true
    entities={entity(EntityType.ENTITY_FIREPLACE,400,200,15)}
    entities[1].Variant=4
    step(Keyboard.KEY_F7)
    assert(input(A.ACTION_RIGHT)==0, "auto should keep control without walking into the fire")
    step(Keyboard.KEY_F8)
    assert(input(0)==nil)
    count=2
    step(Keyboard.KEY_F8)
    assert(input(0)==nil)
    count=1
    step()
    assert(input(0)==nil)
    door,entities=true,{}
    step(Keyboard.KEY_F8)
    assert(input(A.ACTION_RIGHT)==1)
    -- Found Soul is enumerated as another player when the trinket is picked up.
    -- Only the owner should receive input, even when twins are in the roster.
    local getPlayer=Isaac.GetPlayer
    local baby=entity(EntityType.ENTITY_PLAYER,120,160,8)
    baby.Variant,baby.SubType,baby.ControllerIndex=1,BabySubType.BABY_FOUND_SOUL,0
    local esau=entity(EntityType.ENTITY_PLAYER,85,160,10)
    esau.ControllerIndex=0
    function esau:GetPlayerType() return PlayerType.PLAYER_ESAU end
    function Isaac.GetPlayer(i) return ({player,baby,esau})[i+1] end
    player.ControllerIndex,count=0,2
    step()
    assert(input(A.ACTION_RIGHT)==1 and input(A.ACTION_RIGHT,baby)==nil,"Found Soul stopped Auto")
    count=1
    step()
    assert(input(A.ACTION_RIGHT)==1)
    local role=player.GetPlayerType
    function player:GetPlayerType() return PlayerType.PLAYER_JACOB end
    count=3
    step()
    assert(input(A.ACTION_RIGHT)==1 and input(A.ACTION_RIGHT,esau)==1 and input(A.ACTION_RIGHT,baby)==nil)
    count,player.GetPlayerType=2,role
    baby.ControllerIndex=1
    step()
    assert(input(A.ACTION_RIGHT)==nil,"independent controller")
    baby.ControllerIndex,baby.SubType=0,BabySubType.BABY_SPIDER
    step(Keyboard.KEY_F8)
    assert(input(A.ACTION_RIGHT)==nil,"ordinary co-op baby")
    count,Isaac.GetPlayer=1,getPlayer
    step(Keyboard.KEY_F8)
    assert(input(A.ACTION_RIGHT)==1)
    cb[C.MC_PRE_GAME_EXIT]()
    assert(input(A.ACTION_RIGHT)==nil)
    init()
    player.health=1
    player.Position=vec(280,160)
    for i=1,8 do
        local angle=i*math.pi/4
        local e=entity(10,280+math.cos(angle)*41,160+math.sin(angle)*41,15)
        e.HitPoints=30
        entities[i]=e
    end
    for i=1,18 do
        step(i==1 and Keyboard.KEY_F8 or nil)
        assert(not status:find("Break out"),"forced unprotected contact at half a heart")
    end
    player.safeUntil=tick+30
    for _=1,4 do step() end
    assert(status:find("Break out"),"ignored damage cooldown")
    return {controls="pass",charge="pass",handoff="pass",fragile="pass",companion="pass"}
end

local function blocked(x,y)
    return room:GetGridCollision(math.floor(y/40+0.5)*15+math.floor(x/40+0.5))~=0
end
local function axis(positive,negative)
    local value=(input(positive) or 0)-(input(negative) or 0)
    if room:IsMirrorWorld() and (positive==A.ACTION_RIGHT or positive==A.ACTION_SHOOTRIGHT) then
        return -value
    end
    return value
end
local function move(radius)
    local p,v=player.Position,player.Velocity
    local x,y=axis(1,0),axis(3,2)
    local speed=4.2*player.MoveSpeed/math.max(1,math.sqrt(x*x+y*y))
    local function fits(px,py)
        if not radius then return not blocked(px,py) end
        return not (blocked(px-radius,py-radius) or blocked(px+radius,py-radius)
            or blocked(px-radius,py+radius) or blocked(px+radius,py+radius))
    end
    if fits(p.X+v.X,p.Y) then p.X=p.X+v.X else v.X=0 end
    if fits(p.X,p.Y+v.Y) then p.Y=p.Y+v.Y else v.Y=0 end
    v.X,v.Y=v.X*0.88+x*speed*0.12,v.Y*0.88+y*speed*0.12
end
local function pickup(variant,x,y,seed)
    local item=entity(EntityType.ENTITY_PICKUP,x,y,8)
    item.Variant,item.SubType,item.Price,item.InitSeed=variant,1,0,seed
    function item:ToPickup() return self end
    function item:IsShopItem() return self.Price~=0 end
    return item
end

function api.supplies()
    local function setup(isClear,items)
        init()
        clear,entities=isClear,items or {}
        return player
    end
    return dofile(testroot.."/supply_cases.lua")(setup,entity,pickup,step,input,move,room,game)
end

function api.catalog()
    return dofile(testroot.."/catalog_cases.lua")()
end

-- Selected starting grants from the REPENTOGON Achievement enum.
-- The regular benchmark keeps the same empty inventory for every role.
local function grants(id,flags)
    if not flags then return end
    local function has(n) return flags:find(","..n..",",1,true)~=nil end
    local T,C,R=PlayerType,CollectibleType,TrinketType
    if id==T.PLAYER_ISAAC and has(29) then player.active=C.COLLECTIBLE_D6
    elseif id==T.PLAYER_CAIN and has(245) then player.trinket=R.TRINKET_PAPER_CLIP
    elseif id==T.PLAYER_EVE and has(248) then player.active=C.COLLECTIBLE_RAZOR_BLADE
    elseif id==T.PLAYER_KEEPER then
        if has(191) then function player:GetNumCoins() return 1 end end
        if has(236) then player.active=C.COLLECTIBLE_WOODEN_NICKEL end
        if has(237) then player.trinket=R.TRINKET_STORE_KEY end
    elseif id==T.PLAYER_SAMSON and has(334) then player.trinket=R.TRINKET_CHILDS_HEART
    elseif id==T.PLAYER_LAZARUS and has(331) then
        function player:HasCollectible(n) return n==C.COLLECTIBLE_ANEMIC end
    elseif id==T.PLAYER_THELOST and has(250) then
        local effects=player:GetEffects()
        function effects:HasCollectibleEffect(n) return n==C.COLLECTIBLE_HOLY_MANTLE end
        function player:GetEffects() return effects end
    end
    player.charged=player.active~=nil
    function player:HasTrinket(t) return self.trinket~=nil and t==self.trinket end
    function player:GetTrinketMultiplier(t) return self:HasTrinket(t) and 1 or 0 end
end

function api.inventoryMatrix(id,flags)
    init()
    clear=true
    grants(id,flags)
    return dofile(testroot.."/inventory_matrix.lua")(id,player,room,level)
end

function api.pickups()
    local function setup(items)
        init()
        clear,entities=true,items or {}
        return player,entities
    end
    return dofile(testroot.."/pickup_cases.lua")(setup,pickup,step,move,room,function() return status end)
end

function api.forgotten()
    local getPlayer=Isaac.GetPlayer
    local function setup(reverse,n)
        init()
        local body=player
        init()
        local soul=player
        count=n or 2
        function Isaac.GetPlayer(i)
            if (i==0)==(not reverse) then return body end
            return soul
        end
        return body,soul,entities,rocks
    end
    local function travel(open)
        clear,door=true,open
    end
    local result=dofile(testroot.."/forgotten_cases.lua")(setup,entity,step,input,move,travel,vec,distance)
    Isaac.GetPlayer=getPlayer
    return result
end

function api.attacks()
    local function setup()
        init()
        player.MaxFireDelay=9
        return player,entities,rocks
    end
    return dofile(testroot.."/attack_cases.lua")(setup,entity,step,axis,move,blocked,vec,distance)
end

function api.field()
    local function setup(items)
        init()
        clear,entities,roomId=true,items or {},84
        function player:CanPickRedHearts() return self.health<self:GetMaxHearts() end
        return player,entities,rocks
    end
    local function travel(i,x,y)
        roomId=i
        player.Position,player.Velocity=vec(x,y),vec(0,0)
        cb[C.MC_POST_NEW_ROOM]()
    end
    return dofile(testroot.."/field_cases.lua")(setup,entity,pickup,step,input,move,room,level,
        function() return status end,travel)
end

-- Change only the starting benefit granted by the achievement. Keep the
-- room and the character fixed between the fixture and control cases.
function api.unlockCase(effect,flags)
    init()
    clear=true
    local T,V,C=PlayerType,PickupVariant,CollectibleType
    local id
    if effect=="d6" then
        id=T.PLAYER_ISAAC
        function room:GetType() return RoomType.ROOM_TREASURE end
        function Isaac.GetItemConfig()
            return {GetCollectible=function()
                return {Type=ItemType.ITEM_PASSIVE,Quality=0,HasTags=function() return false end}
            end}
        end
        local item=pickup(V.PICKUP_COLLECTIBLE,320,160,6)
        item.SubType,item.OptionsPickupIndex=C.COLLECTIBLE_PAGEANT_BOY,0
        entities[1]=item
    elseif effect=="paperClip" then
        id=T.PLAYER_CAIN
        entities[1]=pickup(V.PICKUP_LOCKEDCHEST,320,160,7)
        entities[1].SubType=ChestSubType.CHEST_CLOSED
    elseif effect=="woodenNickel" then
        id=T.PLAYER_KEEPER
    else error("unknown fixture case") end
    function player:GetPlayerType() return id end
    grants(id,flags)
    step(Keyboard.KEY_F8)
    if effect=="paperClip" then
        return (input(A.ACTION_RIGHT)==1 and status:find("Free unlock",1,true)~=nil)
    end
    return input(A.ACTION_ITEM,nil,InputHook.IS_ACTION_TRIGGERED)==true
end

local function prepareRole(id,route,seed,flags)
    init()
    grants(id,flags)
    math.randomseed(seed)
    local T=PlayerType
    function player:GetPlayerType() return id end
    player.ControllerIndex=0
    player.MoveSpeed=math.random(85,135)/100
    player.CanFly=id==T.PLAYER_AZAZEL or id==T.PLAYER_THELOST or id==T.PLAYER_THELOST_B
    player.Position=vec(math.random(1,13)*40,160)
    if id==T.PLAYER_THEFORGOTTEN_B or id==T.PLAYER_JACOB then
        local other=setmetatable({},{__index=player})
        function other:GetPlayerType()
            return id==T.PLAYER_JACOB and T.PLAYER_ESAU or T.PLAYER_THESOUL_B
        end
        function other:GetOtherTwin() return player end
        function player:GetOtherTwin() return other end
        function game:GetNumPlayers() return 2 end
        function Isaac.GetPlayer(i) return i==0 and player or other end
    end
    game.greed=route==12
    if game.greed then game:GetLevel().GreedModeWave=1 end
end

function api.routeChain(id,route,seed,flags)
    prepareRole(id,route,seed,flags)
    local function enter(index,items,newLevel)
        roomId,entities,clear=index,items,true
        player.Position,player.Velocity=vec(280,160),vec(0,0)
        if newLevel then cb[C.MC_POST_NEW_LEVEL]() end
        cb[C.MC_POST_NEW_ROOM]()
    end
    return dofile(testroot.."/route_chain.lua")(route,player,room,game,entity,pickup,enter,
        step,input,move,distance,function() return status end)
end

function api.switchRoom(id,route,seed,flags)
    prepareRole(id,route,seed,flags)
    return dofile(testroot.."/switch_room.lua")(id,route,seed,player,room,game,entities,
        entity,step,move,vec,distance,function() return status end)
end

function api.routes()
    local function setup(items,continued)
        init()
        if continued then cb[C.MC_POST_GAME_STARTED](nil,true) end
        clear,entities,roomId=true,items or {},84
        function player:CanPickRedHearts() return self.health<self:GetMaxHearts() end
        return player
    end
    return dofile(testroot.."/route_cases.lua")(setup,entity,pickup,step,input,move,room,level,game,
        function() return status end,function(value) clear=value end)
end

-- Inspect actual movement through the callback, including collisions with
-- unwanted pickups before the intended one is reached.
function api.decisions()
    local V,H=PickupVariant,HeartSubType
    REPENTANCE_PLUS=true
    local function setup(items)
        init()
        clear,entities=true,items
        player.Position=vec(280,160)
        function player:CanPickRedHearts() return true end
        function player:CanPickSoulHearts() return true end
    end
    local function first()
        for frame=1,200 do
            step(frame==1 and Keyboard.KEY_F8 or nil)
            assert(input(A.ACTION_RIGHT)~=nil, "dropped auto input")
            if status:find("Replan") then return "skip" end
            move(player.Size)
            for _,item in ipairs(entities) do
                if distance(item.Position,player.Position)<20 then return item.InitSeed end
            end
        end
        return "timeout"
    end
    local chest=pickup(V.PICKUP_LOCKEDCHEST,360,160,1)
    local coin=pickup(V.PICKUP_COIN,480,160,2)
    setup({chest,coin})
    keys=1
    assert(first()==2,"spent the last key in transit")
    setup({chest})
    keys=1
    assert(first()=="skip")
    setup({chest})
    keys=2
    assert(first()==1)
    setup({chest})
    function player:HasGoldenKey() return true end
    assert(first()==1)
    setup({chest})
    keys=5
    function player:HasCollectible(id) return id==CollectibleType.COLLECTIBLE_PAY_TO_PLAY end
    assert(first()=="skip","spent coins")
    function player:GetTrinketMultiplier(id) return id==TrinketType.TRINKET_PAPER_CLIP and 1 or 0 end
    step(Keyboard.KEY_F8)
    assert(first()==1)

    local mimic=pickup(V.PICKUP_MIMICCHEST,360,160,3)
    setup({mimic,coin})
    assert(first()==2,"walked into mimic")
    setup({mimic})
    function player:HasTrinket(id) return id==TrinketType.TRINKET_FLAT_FILE end
    assert(first()==3)

    local blended=pickup(V.PICKUP_HEART,360,160,4)
    blended.SubType=H.HEART_BLENDED
    local red=pickup(V.PICKUP_HEART,440,160,5)
    setup({blended,red})
    assert(first()==5,"wasted blended heart")
    setup({blended,red})
    function player:CanPickRedHearts() return false end
    assert(first()==4)

    local low=pickup(V.PICKUP_COLLECTIBLE,360,160,6)
    local high=pickup(V.PICKUP_COLLECTIBLE,440,160,7)
    low.SubType,high.SubType=1,2
    low.OptionsPickupIndex,high.OptionsPickupIndex=1,1
    function Isaac.GetItemConfig()
        return {GetCollectible=function(_,id)
            return {Type=ItemType.ITEM_PASSIVE,Quality=id==2 and 4 or 1}
        end}
    end
    setup({low,high})
    assert(first()==7,"took nearest pedestal")
    local config=Isaac.GetItemConfig
    function Isaac.GetItemConfig()
        return {GetCollectible=function(_,id)
            return {Type=ItemType.ITEM_PASSIVE,Quality=id==2 and 4 or 1,AddSoulHearts=id==1 and 2 or 0}
        end}
    end
    setup({low,high})
    player.health=1
    assert(first()==6,"ignored an unlisted item's soul hearts when critical")
    setup({low,high})
    assert(first()==7,"overvalued soul hearts when healthy")
    Isaac.GetItemConfig=config
    high.Position=vec(360,160)
    setup({high,red})
    function player:GetHearts() return 1 end
    assert(first()==5,"ignored critical health")
    setup({high})
    high.Price=-1
    assert(first()=="skip","accepted deal")
    high.Price=0
    high.Position=vec(440,160)
    setup({low,high})
    function level:GetCurses() return LevelCurse.CURSE_OF_BLIND end
    assert(first()=="skip","used hidden quality")
    function level:GetCurses() return 0 end

    local function branch(hp,clips,haveKey)
        setup({})
        keys=haveKey and 1 or 0
        function player:GetHearts() return hp end
        function player:GetTrinketMultiplier() return clips end
        local function gate(id,kind,x,y,locked)
            return {TargetRoomIndex=id,TargetRoomType=kind,Position=vec(x,y),
                IsLocked=function() return locked end, IsOpen=function() return not locked end}
        end
        connections={{
            [0]=gate(2,RoomType.ROOM_DEFAULT,0,160,false),
            [1]=gate(3,RoomType.ROOM_TREASURE,280,0,true),
            [2]=gate(4,RoomType.ROOM_BOSS,560,160,false),
            [3]=gate(5,RoomType.ROOM_PLANETARIUM,280,320,true)
        }}
        for frame=1,160 do
            step(frame==1 and Keyboard.KEY_F8 or nil)
            move(player.Size)
            for _,d in pairs(connections[1]) do
                if distance(player.Position,d.Position)<36 then return d.TargetRoomType end
            end
        end
    end
    assert(branch(6,1,false)==RoomType.ROOM_DEFAULT)
    assert(branch(6,0,true)==RoomType.ROOM_PLANETARIUM)
    assert(branch(6,3,false)==RoomType.ROOM_PLANETARIUM)
    assert(branch(1,0,false)==RoomType.ROOM_BOSS)
    return {locks="pass",hazards="pass",hearts="pass",choices="pass",branches="pass"}
end

-- The key is one room beyond a locked treasure branch. The player must
-- remember it, backtrack, collect the reward, then return to the boss door.
local function floorLayout(rotation)
    connections={{},{},{},{}}
    local function connect(from,to,slot,kind)
        local x,y=({0,280,560,280})[slot+1],({160,0,160,320})[slot+1]
        local d={Position=vec(x,y),TargetRoomType=kind,TargetRoomIndex=to,
            locked=kind==RoomType.ROOM_TREASURE}
        function d:IsOpen() return not self.locked end
        function d:IsLocked() return self.locked end
        connections[from][slot]=d
    end
    local function pair(from,to,slot,kind)
        connect(from,to,(slot+rotation)%4,kind)
        connect(to,from,(slot+rotation+2)%4,RoomType.ROOM_DEFAULT)
    end
    pair(1,2,2,RoomType.ROOM_DEFAULT)
    pair(1,3,1,RoomType.ROOM_TREASURE)
    pair(2,4,2,RoomType.ROOM_BOSS)
    clear=true
    player.Position=vec(280,160)
end

-- A durable pack closes around a stationary player. The goal is to break
-- contact and reach open ground, not to outlast the wave by trading hits.
local function siege(seed,limit,interval,gap)
    local corner=seed%2==0
    local start=corner and vec(33,33) or vec(280,160)
    player.Position=vec(start.X,start.Y)
    player.MoveSpeed=math.random(85,130)/100
    local p=player.Position
    local trace,hits={},0
    local rotation=math.random()*math.pi/4
    local shots={}
    local function finish(result)
        return {result=result,hits=hits,frames=tick,x=math.floor(p.X),y=math.floor(p.Y),
            seed=seed,status=status,foes=#entities},trace
    end
    for i=0,(corner and 2 or 7) do
        if not gap or i~=1 then
            local angle=i*math.pi/4+(corner and 0 or rotation)
            local e=entity(10,start.X+math.cos(angle)*41,start.Y+math.sin(angle)*41,15)
            e.HitPoints=30
            entities[#entities+1]=e
        end
    end
    for frame=1,math.min(limit,220) do
        for _,b in ipairs(shots) do entities[#entities+1]=b end
        step(frame==1 and Keyboard.KEY_F8 or nil)
        for _=1,#shots do table.remove(entities) end
        move(player.Size)
        local nearest=math.huge
        for _,e in ipairs(entities) do
            local q=e.Position
            local d=distance(p,q)
            nearest=math.min(nearest,d)
            if d<e.Size+player.Size and player:GetDamageCooldown()==0 then
                hits=hits+1
                player.health=player.health-1
                player.safeUntil=tick+30
            end
            -- Alternate pursuers and a stationary ring of shooters.
            local speed=(gap or seed%4<2) and 0 or 0.85
            if not gap and speed==0 and frame%24==12 then
                shots[#shots+1]=entity(EntityType.ENTITY_PROJECTILE,q.X,q.Y,5)
                shots[#shots].Velocity=vec((p.X-q.X)*4/math.max(d,1),(p.Y-q.Y)*4/math.max(d,1))
            end
            e.Velocity=vec((p.X-q.X)*speed/math.max(d,1),(p.Y-q.Y)*speed/math.max(d,1))
            q.X,q.Y=q.X+e.Velocity.X,q.Y+e.Velocity.Y
        end
        for i=#shots,1,-1 do
            local b=shots[i]
            local q=b.Position
            q.X,q.Y=q.X+b.Velocity.X,q.Y+b.Velocity.Y
            if distance(q,p)<15 and player:GetDamageCooldown()==0 then
                hits=hits+1
                player.health,player.safeUntil=player.health-1,tick+30
            end
            if blocked(q.X,q.Y) or distance(q,p)<15 then table.remove(shots,i) end
        end
        if interval>0 and frame%interval==0 then
            trace[#trace+1]=string.format("%d %s (%.0f,%.0f) hp=%d clearance=%.0f",
                frame,status,p.X,p.Y,player.health,nearest-25)
        end
        if hits>(gap and 0 or 1) then return finish("excess damage") end
        if nearest>65 and distance(start,p)>90 then return finish("win") end
    end
    return finish("trapped")
end

-- A one-tile opening faces away from the starting side. A pit in some
-- openings blocks walking but leaves a straight shot from the far side.
local function nestLayout(seed)
    local dir=({{1,0},{0,1},{-1,0},{0,-1}})[seed%4+1]
    local dx,dy=dir[1],dir[2]
    local offset=math.random(-8,8)
    local nest=entity(EntityType.ENTITY_NEST,280+dy*offset,160+dx*offset,14)
    nest.HitPoints,nest.InitSeed=20,seed
    entities[1]=nest
    player.Position=vec(280-dx*120+dy*40,160-dy*120+dx*40)
    for h=-1,1 do
        for w=-1,1 do
            if (h~=0 or w~=0) and (w~=dx or h~=dy) then rocks[67+h*15+w]=true end
        end
    end
    local stride=15*dy+dx
    if seed%8>=4 then
        rocks[67+stride]="pit"
    else
        -- The only firing tile is beside the nest, reached from the side.
        rocks[67+2*stride]=true
        rocks[67+stride+15*dx+dy]=nil
    end
    -- A non-grid obstruction can intercept tears in an apparently clear
    -- lane. The second opening still works if the pilot changes sides.
    local intercept
    if seed%32>=16 then
        intercept=67-stride
        rocks[intercept]="pit"
    end
    return nest,vec(280+dx*80+dy*40,160+dy*80+dx*40),intercept
end

function api.run(mode,seed,limit,interval)
    init()
    math.randomseed(seed)
    if mode=="siege" or mode=="gap" then return siege(seed,limit,interval,mode=="gap") end
    local trace, tears, hits, lastHit, lastShot = {},{},0,-50,-15
    local route = mode=="route" or mode=="maze"
    local boss = mode=="boss"
    local crowd=mode=="crowd"
    local moving = mode=="strafe" or crowd
    local volley = mode=="volley"
    local floor = mode=="floor"
    local mushroom=mode=="mushroom"
    local complex = moving or volley or floor or mode=="nest" or mushroom
    local shots,landed,flicks=0,0,0
    function player:HasWeaponType(kind) return kind==WeaponType.WEAPON_TEARS end
    function player:GetTearMovementInheritance()
        local drift=complex and 0.5 or 0
        return vec(self.Velocity.X*drift,self.Velocity.Y*drift)
    end
    if complex then
        player.MoveSpeed=math.random(85,145)/100
        player.TearRange=math.random(180,310)
    end
    local foes = (route or floor) and 0 or ((mode=="crossfire" or moving) and 2 or 1)
    if crowd then foes=6 end
    local coin,unlocked,reward,bossLoot
    if floor then floorLayout(seed%4) end
    if route then
        door,clear=true,true
        coin=pickup(PickupVariant.PICKUP_COIN,200,math.random(1,7)*40,1)
        entities[1]=coin
    end
    if mode=="pillars" or mode=="maze" or volley then
        for row=2,6 do rocks[row*15+7]=true end
    end
    local nest,opening,intercept,killFrame
    if mode=="nest" or mushroom then nest,opening,intercept=nestLayout(seed) end
    if mushroom then
        nest.Type,nest.HitPoints=EntityType.ENTITY_MUSHROOM,23
        for i,block in pairs(rocks) do if block==true then rocks[i]="mushroom" end end
    end
    for i=1,nest and 0 or foes do
        local e=entity(10,math.random(360,500),math.random(42,278),boss and 24 or 13)
        e.HitPoints=(boss or volley) and 15 or 4
        if moving then e.Velocity.Y=i==1 and 2.1 or -2.1 end
        if crowd then
            e.Position=vec(250+i*42,math.random(50,270))
            e.Velocity.Y=(i%2==0 and -1 or 1)*math.random(14,31)/10
            e.HitPoints,e.InitSeed=3,i
        end
        entities[i]=e
    end
    local p=player.Position
    local function finish(result)
        return {result=result,seed=seed,frames=tick,hits=hits,foes=foes,
            x=math.floor(p.X),y=math.floor(p.Y),status=status,room=roomId,nestKilled=killFrame,
            shots=shots,landed=landed,flicks=flicks},trace
    end
    local function hit()
        if tick-lastHit>30 then
            hits,lastHit=hits+1,tick
            player.safeUntil,player.health=tick+30,6-hits
        end
    end
    local function travel()
        for i=#entities,1,-1 do
            local item=entities[i]
            if item.Type==EntityType.ENTITY_PICKUP and distance(item.Position,p)<20 then
                if item.Price~=0 then return "bought item" end
                if item.Variant==PickupVariant.PICKUP_KEY then keys=1 else reward=true end
                table.remove(entities,i)
            end
        end
        for _,d in pairs(connections[roomId]) do
            if distance(p,d.Position)<36 then
                if d.locked then
                    if keys==0 then return "locked" end
                    keys,unlocked,d.locked=0,true,false
                end
                roomId=d.TargetRoomIndex
                entities,tears={},{}
                p.X,p.Y=520-d.Position.X*6/7,280-d.Position.Y*0.75
                player.Velocity=vec(0,0)
                if roomId==2 and keys==0 and not unlocked then
                    entities[1]=pickup(PickupVariant.PICKUP_KEY,280,160,2)
                elseif roomId==3 and not reward then
                    entities[1]=pickup(PickupVariant.PICKUP_COIN,360,200,3)
                    entities[2]=pickup(PickupVariant.PICKUP_COIN,280,160,4)
                    entities[2].Price=5
                elseif roomId==4 then
                    if not reward then return "missed treasure" end
                    boss,clear,foes=true,false,1
                    entities[1]=entity(10,math.random(200,360),math.random(120,200),24)
                    entities[1].HitPoints=12
                end
                cb[C.MC_POST_NEW_ROOM]()
                assert(input(0)==nil)
                break
            end
        end
    end
    for frame=1,limit do
        if mushroom and frame%70==45 then
            for j=0,3 do
                local a=math.pi*(j/2+(frame%140==45 and 0 or 0.25))
                local b=entity(9,nest.Position.X,nest.Position.Y,5)
                b.Velocity=vec(5*math.cos(a),5*math.sin(a))
                entities[#entities+1]=b
            end
        elseif nest and not mushroom and not killFrame and seed%16>=8 and frame%85==45 then
            local spider=entity(EntityType.ENTITY_SPIDER,opening.X,opening.Y,8)
            spider.HitPoints=2
            entities[#entities+1]=spider
            foes=foes+1
        end
        for _,t in ipairs(tears) do
            local e=entity(EntityType.ENTITY_TEAR,t.pos.X,t.pos.Y,5)
            e.Velocity=vec(t.vx,t.vy)
            e.SpawnerType,e.CollisionDamage=EntityType.ENTITY_PLAYER,nest and player.Damage or 1
            entities[#entities+1]=e
        end
        step(frame==1 and Keyboard.KEY_F8 or nil)
        for _=1,#tears do table.remove(entities) end
        move(complex and player.Size)
        if floor and clear and not exit then
            local failure=travel()
            if failure then return finish(failure) end
        end
        if coin and distance(coin.Position,p)<20 then entities,coin={},nil end
        if door and p.X>524 and math.abs(p.Y-160)<18 then
            return finish(coin and "missed coin" or "win")
        end
        if bossLoot and distance(p,bossLoot.Position)<20 then
            table.remove(entities,1)
            bossLoot=nil
        end
        if exit and distance(p,vec(280,160))<20 then
            return finish(bossLoot and "missed boss loot" or "win")
        end
        local sx,sy=axis(5,4),axis(7,6)
        if (sx~=0 or sy~=0) and tick-lastShot>=10 then
            shots=shots+1
            local drift=complex and 0.5 or 0
            tears[#tears+1]={pos=vec(p.X,p.Y),vx=sx*10+player.Velocity.X*drift,
                vy=sy*10+player.Velocity.Y*drift,age=0,origin=vec(p.X,p.Y),horizontal=sx~=0}
            lastShot=tick
        end
        for k=#tears,1,-1 do
            local t=tears[k]
            local q=t.pos
            q.X,q.Y,t.age=q.X+t.vx,q.Y+t.vy,t.age+1
            local tile=math.floor(q.Y/40+0.5)*15+math.floor(q.X/40+0.5)
            if tile==intercept or (blocked(q.X,q.Y) and rocks[tile]~="pit") or t.age*10>player.TearRange then
                table.remove(tears,k)
            else
                for _,e in ipairs(entities) do
                    if e:IsActiveEnemy() and distance(e.Position,q)<e.Size+5 then
                        landed=landed+1
                        local lateral=t.horizontal and e.Position.Y-t.origin.Y or e.Position.X-t.origin.X
                        if math.abs(lateral)>e.Size+5 then flicks=flicks+1 end
                        local scale=mushroom and frame%70<40 and 0.25 or 1
                        e.HitPoints=e.HitPoints-(nest and player.Damage or 1)*scale
                        table.remove(tears,k)
                        break
                    end
                end
            end
        end
        for i=#entities,1,-1 do
            local e=entities[i]
            local q,v=e.Position,e.Velocity
            local d=math.max(1,distance(p,q))
            if e:IsActiveEnemy() then
                if e.HitPoints<=0 then
                    table.remove(entities,i)
                    foes=foes-1
                    if e==nest and not mushroom then
                        killFrame=frame
                        local spider=entity(EntityType.ENTITY_SPIDER,opening.X,opening.Y,10)
                        spider.HitPoints=6
                        entities[#entities+1]=spider
                        foes=foes+1
                    end
                    if foes==0 then
                        if not boss then return finish("win") end
                        clear,exit=true,true
                        if floor then
                            local x=p.X>280 and 120 or 440
                            local y=p.Y>160 and 80 or 240
                            bossLoot=pickup(PickupVariant.PICKUP_COIN,x,y,5)
                            table.insert(entities,1,bossLoot)
                        end
                    end
                elseif mushroom and e==nest then
                    if d<10+e.Size then hit() end
                elseif e~=nest then
                    if d<10+e.Size then hit() end
                    local dx,dy=(p.X-q.X)/d,(p.Y-q.Y)/d
                    if e.Type==EntityType.ENTITY_SPIDER then
                        v.X,v.Y=dx*1.5,dy*1.5
                        if not blocked(q.X+v.X,q.Y) then q.X=q.X+v.X end
                        if not blocked(q.X,q.Y+v.Y) then q.Y=q.Y+v.Y end
                    elseif mode=="pursuit" then
                        v.X,v.Y=dx*2,dy*2
                        q.X,q.Y=q.X+v.X,q.Y+v.Y
                    else
                        if moving then
                            if q.Y<44 or q.Y>276 then v.Y=-v.Y end
                            q.Y=q.Y+v.Y
                        end
                        if frame%((boss or volley) and 19 or 32)==0 and (not crowd or i%3==0) then
                            local fan=volley and 2 or 0
                            for j=-fan,fan do
                                local c,s=math.cos(j*0.24),math.sin(j*0.24)
                                local b=entity(9,q.X,q.Y,5)
                                b.Velocity=vec((dx*c-dy*s)*5,(dy*c+dx*s)*5)
                                entities[#entities+1]=b
                            end
                        end
                    end
                end
            elseif e.Type==9 then
                q.X,q.Y=q.X+v.X,q.Y+v.Y
                if d<15 then hit() end
                if d<15 or blocked(q.X,q.Y) then table.remove(entities,i) end
            end
        end
        if hits>=6 then return finish("dead") end
        if interval>0 and frame%interval==0 then
            local foe=entities[1]
            local target=foe and foe:IsActiveEnemy() and string.format(" enemy=(%.0f,%.0f) hp=%.1f",
                foe.Position.X,foe.Position.Y,foe.HitPoints) or ""
            trace[#trace+1]=string.format("%d room=%d %s (%d,%d) hp=%d aim=%d,%d%s",frame,roomId,status,
                math.floor(p.X),math.floor(p.Y),6-hits,sx,sy,target)
        end
    end
    return finish("timeout")
end
return api
