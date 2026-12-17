-- Linked decision checkpoints, not a dungeon generator. The host supplies
-- cleared rooms and open branches. Only actual movement or an item input
-- advances a checkpoint. A wrong exit or unwanted pedestal fails immediately.
return function(route,p,room,game,entity,pickup,enter,step,input,move,distance,status)
    local K,R,G,C=Keyboard,RoomType,GridRooms,CollectibleType
    local level=game:GetLevel()
    local target=game.greed and "Greed" or include("routes").names[route]
    local owned,base={},p.HasCollectible
    function p:HasCollectible(id) return owned[id] or base(self,id) end
    local stage,kind,alt,doors,cells,items,events,mirror,xl
    function room:IsMirrorWorld() return mirror==true end
    function level:GetStage() return xl and stage==2 and 1 or stage end
    function level:GetCurses()
        if not alt or stage~=2 then return 0 end
        return xl and LevelCurse.CURSE_OF_LABYRINTH or LevelCurse.CURSE_OF_BLIND
    end
    function level:GetStageType()
        if stage==10 and target~="Dark" then return StageType.STAGETYPE_WOTL end
        if xl and stage==2 then return StageType.STAGETYPE_REPENTANCE_B end
        return alt and StageType.STAGETYPE_REPENTANCE or 0
    end
    function room:GetType() return kind end
    function room:GetDoor(slot) return doors[slot] end
    function room:GetGridEntity(i) return cells[i] end
    local frames,path=0,{}
    local function start(n,t,index,alternate)
        local newLevel=n~=stage or alternate~=alt
        stage,kind,alt,doors,cells,items,events=n,t,alternate,{},{},{},{}
        enter(index or 84,items,newLevel)
    end
    local function gate(name,index,t,slot,closed)
        local pos=room:GetDoorSlotPosition(slot)
        doors[slot]={TargetRoomIndex=index,TargetRoomType=t,Position=pos,
            IsOpen=function() return not closed end,IsLocked=function() return closed==true end}
        events[name]=function() return distance(p.Position,pos)<35 end
    end
    local function grid(name,i,variant,plate)
        cells[i]={State=0,GetVariant=function() return variant end,GetType=function()
            return plate and GridEntityType.GRID_PRESSURE_PLATE or GridEntityType.GRID_TRAPDOOR
        end}
        events[name]=function() return distance(p.Position,room:GetGridPosition(i))<14 end
    end
    local function split()
        local x=math.random(2)==1 and 160 or 400
        local light=entity(EntityType.ENTITY_EFFECT,x,160,12)
        light.Variant,light.InitSeed=EffectVariant.HEAVEN_LIGHT_DOOR,9
        items[#items+1]=light
        events.light=function() return distance(p.Position,light.Position)<14 end
        grid("down",60+(560-x)/40,0)
    end
    local function pedestal(name,id,x)
        local item=pickup(PickupVariant.PICKUP_COLLECTIBLE,x,160,x)
        item.SubType=id
        items[#items+1]=item
        events[name]=function() return distance(p.Position,item.Position)<18 end
    end
    local function drive(expected)
        for _=1,190 do
            frames=frames+1
            step(frames==1 and K.KEY_F8 or nil)
            if not status():find("/ "..target.."]",1,true) then return "route changed: "..status() end
            move(p.Size)
            for label,trigger in pairs(events) do
                if trigger() then
                    path[#path+1]=label
                    if label~=expected then return "wanted "..expected..", touched "..label end
                    return
                end
            end
        end
        return "timeout at "..expected.." / "..status()
    end
    -- Visit the fire and mirror in either order. A closed mirror must be
    -- remembered before becoming a ghost. The real and mirrored rooms use
    -- the same grid indices, but their explored doors are independent.
    local function mirrorTrip(slot)
        xl=slot==0
        local T=PlayerType
        local id=p:GetPlayerType()
        local ghost=id==T.PLAYER_THELOST or id==T.PLAYER_THELOST_B or id==T.PLAYER_THEFORGOTTEN_B
        local fireIndex,treasureIndex=85-slot,86-slot*2
        local function whiteFire()
            start(2,R.ROOM_DEFAULT,fireIndex,true)
            local fire=entity(EntityType.ENTITY_FIREPLACE,280,80,12)
            fire.Variant,fire.HitPoints=4,5
            items[1]=fire
            events.fire=function() return distance(p.Position,fire.Position)<18 end
            gate("toward-mirror",84,R.ROOM_DEFAULT,slot)
        end
        local function mirrorRoom()
            start(2,R.ROOM_DEFAULT,84,true)
            gate("enter",G.ROOM_MIRROR_IDX,R.ROOM_DEFAULT,slot,true)
            gate("toward-fire",fireIndex,R.ROOM_DEFAULT,2-slot)
        end
        local err
        if slot==0 then
            whiteFire()
            err=drive("toward-mirror")
            if err then return err end
        end
        mirrorRoom()
        if not ghost then
            err=drive("toward-fire")
            if err then return err end
            whiteFire()
            err=drive("fire")
            if err then return err end
            p.ghost=true
            events.fire=nil
            err=drive("toward-mirror")
            if err then return err end
            mirrorRoom()
        end
        err=drive("enter")
        if err then return err end
        mirror=true
        start(2,R.ROOM_DEFAULT,84,true)
        -- LTTK 8RE1 bounced back through the same glass every 16 frames.
        -- Start just inside the threshold with the exit still in reach.
        p.Position.X=slot==0 and 60 or 500
        gate("mirror",G.ROOM_MIRROR_IDX,R.ROOM_DEFAULT,slot,true)
        gate("inside",fireIndex,R.ROOM_DEFAULT,2-slot)
        err=drive("inside")
        if err then return err end
        start(2,R.ROOM_DEFAULT,fireIndex,true)
        gate("return",84,R.ROOM_DEFAULT,slot)
        gate("treasure",treasureIndex,R.ROOM_TREASURE,2-slot,true)
        gate("risk",97,R.ROOM_BOSS,3)
        err=drive("treasure")
        if err then return err end
        start(2,R.ROOM_TREASURE,treasureIndex,true)
        gate("back",fireIndex,R.ROOM_DEFAULT,slot)
        pedestal("knife",C.COLLECTIBLE_KNIFE_PIECE_1,280)
        items[1].Position.Y=80
        err=drive("knife")
        if err then return err end
        owned[C.COLLECTIBLE_KNIFE_PIECE_1]=true
        items[1],events.knife=nil,nil
        err=drive("back")
        if err then return err end
        start(2,R.ROOM_DEFAULT,fireIndex,true)
        gate("return",84,R.ROOM_DEFAULT,slot)
        gate("risk",97,R.ROOM_BOSS,3)
        err=drive("return")
        if err then return err end
        start(2,R.ROOM_DEFAULT,84,true)
        gate("mirror",G.ROOM_MIRROR_IDX,R.ROOM_DEFAULT,slot,true)
        gate("inside",fireIndex,R.ROOM_DEFAULT,2-slot)
        err=drive("mirror")
        if err then return err end
        mirror,p.ghost=false,false
        mirrorRoom()
        if ghost and slot==2 then return drive("toward-fire") end
        gate("outside",97,R.ROOM_DEFAULT,3)
        return drive("outside")
    end
    if not game.greed then for _=2,route do step(K.KEY_F9) end end
    local function chain()
        local err
        local slot=math.random(0,1)*2
        if target=="Auto" then return mirrorTrip(slot) end
        if game.greed then
            start(1,R.ROOM_DEFAULT)
            grid("wave",math.random(2)==1 and 63 or 71,2,true)
            err=drive("wave")
            if err then return err end
            level.GreedModeWave=10
            cells,events={},{}
            gate("greed",97,R.ROOM_GREED_EXIT,3)
            err=drive("greed")
            if err then return err end
            start(1,R.ROOM_GREED_EXIT,97)
            grid("down",37,0)
            return drive("down")
        end
        start(2,R.ROOM_BOSS)
        grid("down",97,0)
        gate("water",G.ROOM_SECRET_EXIT_IDX,R.ROOM_SECRET_EXIT,slot)
        if target=="Mother" then
            err=drive("water")
            if err then return err end
            start(2,R.ROOM_SECRET_EXIT,G.ROOM_SECRET_EXIT_IDX)
            grid("down",37,0)
            err=drive("down")
            if err then return err end
            err=mirrorTrip(slot)
            if err then return err end
            start(2,R.ROOM_BOSS,85,true)
            grid("down",97,0)
            gate("mines",G.ROOM_SECRET_EXIT_IDX,R.ROOM_SECRET_EXIT,2-slot)
            err=drive("mines")
            if err then return err end
            -- Resume at the final rail switch and in the chase reward room.
            start(4,R.ROOM_DEFAULT,84,true)
            grid("rail",63,3,true)
            err=drive("rail")
            if err then return err end
            cells[63].State,events.rail=3,nil
            gate("cart",G.ROOM_MINESHAFT_IDX,R.ROOM_DEFAULT,slot)
            err=drive("cart")
            if err then return err end
            start(4,R.ROOM_DEFAULT,83,true)
            pedestal("knife2",C.COLLECTIBLE_KNIFE_PIECE_2,400)
            err=drive("knife2")
            if err then return err end
            owned[C.COLLECTIBLE_KNIFE_PIECE_2]=true
            start(4,R.ROOM_BOSS,85,true)
            grid("down",97,0)
            gate("mausoleum",G.ROOM_SECRET_EXIT_IDX,R.ROOM_SECRET_EXIT,2-slot)
            err=drive("mausoleum")
            if err then return err end
            start(6,R.ROOM_BOSS,85,true)
            grid("down",97,0)
            gate("flesh",G.ROOM_SECRET_EXIT_IDX,R.ROOM_SECRET_EXIT,1)
            return drive("flesh")
        end
        err=drive("down")
        if err then return err end
        start(6,R.ROOM_BOSS)
        local x=math.random(2)==1 and 160 or 400
        pedestal("polaroid",C.COLLECTIBLE_POLAROID,x)
        pedestal("negative",C.COLLECTIBLE_NEGATIVE,560-x)
        grid("down",97,0)
        gate("rush",G.ROOM_BOSSRUSH_IDX,R.ROOM_BOSSRUSH,1)
        if target=="Beast" then p.card=Card.CARD_FOOL end
        if target~="Isaac" and target~="Satan" then
            err=drive(target=="Dark" and "negative" or "polaroid")
            if err then return err end
            owned[target=="Dark" and C.COLLECTIBLE_NEGATIVE or C.COLLECTIBLE_POLAROID]=true
            items[1],items[2],events.polaroid,events.negative=nil,nil,nil,nil
        end
        if target=="Rush" then return drive("rush") end
        if target=="Beast" then
            events.fool=function() return input(ButtonAction.ACTION_PILLCARD)==1 end
            err=drive("fool")
            if err then return err end
            p.card=0
            start(6,R.ROOM_DEFAULT,85)
            gate("ascent",G.ROOM_SECRET_EXIT_IDX,R.ROOM_SECRET_EXIT,slot)
            return drive("ascent")
        end
        err=drive("down")
        if err then return err end
        start(8,R.ROOM_BOSS)
        split()
        gate("hush",G.ROOM_BLUE_WOOM_IDX,R.ROOM_DEFAULT,1)
        if target=="Hush" or target=="Void" then
            err=drive("hush")
            if err then return err end
            start(8,R.ROOM_DEFAULT,G.ROOM_BLUE_WOOM_IDX)
            grid("blue",97,0)
            err=drive("blue")
            if err or target=="Hush" then return err end
            start(9,R.ROOM_BOSS)
            split()
            grid("void",37,1)
            return drive("void")
        end
        err=drive((target=="Dark" or target=="Satan") and "down" or "light")
        if err or target=="Isaac" or target=="Satan" then return err end
        start(10,R.ROOM_BOSS)
        local chest=pickup(PickupVariant.PICKUP_BIGCHEST,280,80,71)
        items[1]=chest
        events.next=function() return distance(p.Position,chest.Position)<18 end
        err=drive("next")
        if err then return err end
        start(11,R.ROOM_DEFAULT)
        gate("mega",G.ROOM_MEGA_SATAN_IDX,R.ROOM_BOSS,slot)
        gate("normal",85,R.ROOM_DEFAULT,2-slot)
        return drive(target=="Mega" and "mega" or "normal")
    end
    local error=chain()
    return frames,table.concat(path,">"),error or ""
end
