return function(setup,entity,pickup,step,input,move,room,level,game,status,setClear)
    local K,A,V,R,G,C=Keyboard,ButtonAction,PickupVariant,RoomType,GridRooms,CollectibleType
    local cells,doors,layout,kind,stage,alt,mirror
    function level:GetRoomByIdx(i)
        return {SafeGridIndex=i,Data=layout[i] and {Type=layout[i]}}
    end
    function level:GetStage() return stage end
    function level:GetStageType() return alt and StageType.STAGETYPE_REPENTANCE or 0 end
    function room:GetDoor(slot) return doors[slot] end
    function room:GetType() return kind end
    function room:GetGridEntity(i) return cells[i] end
    function room:IsMirrorWorld() return mirror end
    local function gate(slot,id,target,locked)
        doors[slot]={TargetRoomIndex=id,TargetRoomType=target,Position=room:GetDoorSlotPosition(slot),
            IsOpen=function() return not locked end,IsLocked=function() return locked end}
    end
    local function grid(i,t,v)
        cells[i]={State=0,GetType=function() return t end,GetVariant=function() return v or 0 end}
    end
    local function start(items,continued)
        cells,doors,layout,kind,stage,alt,mirror={},{},{},R.ROOM_DEFAULT,1,false,false
        game.TimeCounter=0
        local p=setup(items,continued)
        function p:GetNumCoins() return self.coins or 0 end
        function p:GetNumBombs() return self.bombs or 2 end
        function p:GetNumKeys() return self.keys or 0 end
        function p:GetPlayerType() return self.character or PlayerType.PLAYER_ISAAC end
        function p:HasCollectible(id) return self.owned==id end
        return p
    end
    local function expect(label,key)
        step(key)
        assert(status():find(label,1,true),label.." expected, got "..status())
    end
    local function pulse(action,frames)
        local uses=0
        for i=1,frames do
            step(i==1 and K.KEY_F8 or nil)
            if input(action)==1 then uses=uses+1 end
            move()
        end
        return uses
    end
    local p
    for _,target in ipairs({R.ROOM_SECRET,R.ROOM_SUPERSECRET}) do
        p=start()
        layout[85]=target
        -- Brake before placement, then wait for the retreat to finish.
        assert(pulse(A.ACTION_BOMB,205)==1,"wall spent more or less than one bomb")
        assert(p.Position.X<400,"stayed next to the wall")
        gate(2,85,target)
        expect(target==R.ROOM_SECRET and "Secret" or "Super secret")
    end
    p=start()
    grid(67,GridEntityType.GRID_PRESSURE_PLATE)
    setClear(false)
    expect("Switch",K.KEY_F8)
    assert(input(A.ACTION_RIGHT)==1)
    p=start()
    layout[85]=R.ROOM_SECRET
    p.MoveSpeed=0.5
    assert(pulse(A.ACTION_BOMB,240)==0,"insufficient retreat time")
    p=start()
    layout[86]=R.ROOM_ULTRASECRET
    p.active,p.charged=C.COLLECTIBLE_RED_KEY,true
    assert(pulse(A.ACTION_ITEM,135)==1)
    p=start()
    p.card=Card.CARD_CRACKED_KEY
    layout[86]=R.ROOM_ULTRASECRET
    assert(pulse(A.ACTION_PILLCARD,135)==1)
    p=start()
    layout[85]=R.ROOM_SECRET
    step(K.KEY_F6)
    assert(pulse(A.ACTION_BOMB,120)==0)
    step(K.KEY_F6)

    local slot=entity(EntityType.ENTITY_SLOT,240,160,14)
    slot.Variant,slot.InitSeed=2,501
    p=start({slot})
    expect("Donate",K.KEY_F8)
    for _=1,55 do
        move()
        if p.Position.X>=217 and p.health==6 then p.health=5 step() break end
        step()
    end
    assert(p.health==5)
    expect("Retreat")
    for _=1,65 do move() step() end
    assert(input(A.ACTION_RIGHT)==nil and math.abs(p.Position.X-240)+math.abs(p.Position.Y-160)>65)
    p=start({slot})
    p.character=PlayerType.PLAYER_KEEPER
    expect("Manual travel",K.KEY_F8)
    slot.Variant=4
    p=start({slot})
    p.coins=15
    expect("Manual travel",K.KEY_F8)
    p.coins=16
    expect("Beggar")
    slot.Variant=7
    p.keys=2
    expect("Manual travel")
    p.keys=3
    expect("Key master")
    local function sacrifice(hp,options)
        local o=options or {}
        local items={}
        p=start(items,o.continued)
        p.health,kind,p.owned=hp,R.ROOM_SACRIFICE,o.item
        p.character,p.shield=o.character,o.shield
        p.MoveSpeed=o.speed or 1
        function p:GetMaxHearts() return hp end
        if o.soul then
            function p:GetHearts() return 0 end
            function p:GetMaxHearts() return 0 end
            function p:GetSoulHearts() return self.health end
        end
        if o.heal then items[1]=pickup(V.PICKUP_HEART,120,160,911) end
        grid(67,GridEntityType.GRID_SPIKES)
        local spike=cells[67]
        spike.VarData=o.spent
        local hits,last,away=0,-100,true
        for i=1,1150 do
            step(i==1 and K.KEY_F8 or nil)
            move()
            local x,y=p.Position.X,p.Position.Y
            if items[1] and p.health<hp and (x-120)^2+(y-160)^2<18^2 then
                items[1]=nil
                p.health=math.min(hp,p.health+2)
            end
            local distance=(x-280)^2+(y-160)^2
            if hits==8 and i-last==48 then assert(distance>120^2,"stayed near eighth payout bombs") end
            if distance>45^2 then away=true end
            if distance<18^2 and i-last>28 then
                assert(away,"stayed on the sacrifice spike")
                assert(not o.shield,"approached spike with invincibility")
                away=false
                hits,last=hits+1,i
                if not o.rejected then
                    p.health=p.health-(o.item==C.COLLECTIBLE_WAFER and 1 or 2)
                    p.safeUntil=i+42
                    if spike.VarData then spike.VarData=spike.VarData+1 end
                end
            end
            if i-last>180 and (hits>0 or i>120) then break end
        end
        assert(p.health>=4,"spent the survival reserve")
        return hits
    end
    assert(sacrifice(16)==6,"missed sixth payout")
    assert(sacrifice(16,{soul=true,character=PlayerType.PLAYER_BLUEBABY})==6,"ignored soul heart budget")
    assert(sacrifice(14,{soul=true,heal=true})==0,"counted unusable red heart")
    assert(sacrifice(14,{heal=true})==6,"ignored reachable spare heart")
    assert(sacrifice(14)==0,"spent HP without a reachable payout")
    assert(sacrifice(18)==7,"missed angel item or soul heart")
    assert(sacrifice(20)==7,"stopped on the troll bombs")
    assert(sacrifice(22,{speed=0.75})==7,"slow character risked the eighth hit")
    assert(sacrifice(22)==9,"missed first angel")
    assert(sacrifice(24)==10,"missed resource payout")
    assert(sacrifice(16,{item=C.COLLECTIBLE_WAFER,spent=0})==11,"missed second angel")
    assert(sacrifice(16,{continued=true})==0,"unknown previous sacrifice count")
    assert(sacrifice(16,{continued=true,spent=10})==1,"ignored native count after continue")
    assert(sacrifice(16,{rejected=true})==1,"failed sacrifice retried")
    assert(sacrifice(16,{shield=true})==0)
    assert(sacrifice(16,{character=PlayerType.PLAYER_THELOST})==0)
    assert(sacrifice(16,{spent=11})==0,"entered the dark room by accident")
    p=start()
    gate(2,85,R.ROOM_CURSE)
    expect("Manual travel",K.KEY_F8)
    p.CanFly=true
    expect("Curse")
    gate(2,85,R.ROOM_CHALLENGE)
    expect("Challenge")
    p.health=2
    expect("Manual travel")
    p=start()
    gate(2,G.ROOM_DEVIL_IDX,R.ROOM_DEVIL)
    p.health=3
    expect("Manual travel",K.KEY_F8)
    p.health=6
    expect("Devil")
    gate(2,G.ROOM_DEVIL_IDX,R.ROOM_ANGEL)
    expect("Angel")

    local red=pickup(V.PICKUP_HEART,320,160,5)
    p=start({red})
    p.health,p.character=2,PlayerType.PLAYER_EVE
    function p:GetSoulHearts() return 4 end
    expect("Manual travel",K.KEY_F8)
    p.character=PlayerType.PLAYER_ISAAC
    expect("Heal")
    red.SubType=HeartSubType.HEART_SOUL
    p.character=PlayerType.PLAYER_BETHANY
    expect("Soul charge")
    local light=entity(EntityType.ENTITY_EFFECT,360,160,12)
    light.Variant,light.InitSeed=EffectVariant.HEAVEN_LIGHT_DOOR,9
    p=start({light})
    stage,kind=8,R.ROOM_BOSS
    grid(67,GridEntityType.GRID_TRAPDOOR)
    step(K.KEY_F9)
    expect("Light",K.KEY_F8)
    local big=pickup(V.PICKUP_BIGCHEST,280,80,511)
    p=start({big})
    stage,kind=10,R.ROOM_BOSS
    local originalType=level.GetStageType
    function level:GetStageType() return StageType.STAGETYPE_WOTL end
    expect("Check Chest",K.KEY_F8)
    p.owned=C.COLLECTIBLE_NEGATIVE
    expect("Check Chest")
    p.owned=C.COLLECTIBLE_POLAROID
    expect("Finish")
    level.GetStageType=originalType
    expect("Check Chest")
    p=start({light})
    stage,kind=8,R.ROOM_BOSS
    grid(67,GridEntityType.GRID_TRAPDOOR)
    expect("Light",K.KEY_F8)
    expect("Descend",K.KEY_F9)
    local deal=pickup(V.PICKUP_COLLECTIBLE,280,160,10)
    deal.Price=-1
    function Isaac.GetItemConfig()
        return {GetCollectible=function() return {Quality=4,Type=ItemType.ITEM_PASSIVE} end}
    end
    p=start({deal})
    kind=R.ROOM_DEVIL
    p.health=8
    expect("Deal",K.KEY_F8)
    p.health=6
    expect("Check Dark")
    p=start()
    step(K.KEY_F9)
    kind=R.ROOM_ANGEL
    grid(67,GridEntityType.GRID_STATUE)
    assert(pulse(A.ACTION_BOMB,150)==1)
    p=start()
    gate(2,G.ROOM_MEGA_SATAN_IDX,R.ROOM_BOSS)
    expect("] Mega",K.KEY_F8)
    p=start()
    step(K.KEY_F9)
    kind,stage,game.TimeCounter=R.ROOM_BOSS,6,1201*30
    grid(67,GridEntityType.GRID_TRAPDOOR)
    expect("Timed gate missed",K.KEY_F8)
    gate(2,G.ROOM_BOSSRUSH_IDX,R.ROOM_BOSSRUSH)
    expect("] Rush")
    p=start({light})
    step(K.KEY_F9)
    kind,stage=R.ROOM_BOSS,8
    grid(67,GridEntityType.GRID_TRAPDOOR)
    expect("Check Hush",K.KEY_F8)
    gate(2,G.ROOM_BLUE_WOOM_IDX,R.ROOM_DEFAULT)
    expect("] Hush")
    grid(67,GridEntityType.GRID_TRAPDOOR,1)
    doors={}
    expect("] Void",K.KEY_F9)
    local boss=entity(EntityType.ENTITY_DELIRIUM,400,160,20)
    function boss:IsActiveEnemy() return true end
    boss.boss,boss.HitPoints=true,500
    local items={pickup(V.PICKUP_BIGCHEST,240,160,1)}
    p=start(items)
    stage,kind=12,R.ROOM_BOSS
    expect("Check Void",K.KEY_F8)
    items[2]=boss
    setClear(false)
    step()
    setClear(true)
    items[2]=nil
    step()
    expect("Finish")
    local fire=entity(EntityType.ENTITY_FIREPLACE,320,160,12)
    fire.Variant=4
    p=start({fire})
    step(K.KEY_F9)
    stage,alt=2,true
    gate(0,G.ROOM_MIRROR_IDX,R.ROOM_DEFAULT)
    expect("White fire",K.KEY_F8)
    p.ghost=true
    layout[85]=R.ROOM_SECRET
    p.bombs=4
    expect("Mirror")
    p=start()
    stage,alt,p.owned=4,true,C.COLLECTIBLE_KNIFE_PIECE_1
    grid(67,GridEntityType.GRID_PRESSURE_PLATE,3)
    expect("Rail switch",K.KEY_F8)
    cells[67].State=3
    grid(97,GridEntityType.GRID_TRAPDOOR)
    kind=R.ROOM_BOSS
    expect("Check knife")
    p=start()
    stage,alt,kind=6,true,R.ROOM_BOSS
    grid(97,GridEntityType.GRID_TRAPDOOR)
    gate(1,G.ROOM_SECRET_EXIT_IDX,R.ROOM_SECRET_EXIT,true)
    expect("Check knife",K.KEY_F8)
    function p:HasCollectible(n) return n==C.COLLECTIBLE_KNIFE_PIECE_1 or n==C.COLLECTIBLE_KNIFE_PIECE_2 end
    expect("Flesh door")
    for _=1,110 do move() step() end
    assert(input(A.ACTION_SHOOTUP)==1,"did not aim quest knife at closed flesh door")
    gate(1,G.ROOM_SECRET_EXIT_IDX,R.ROOM_SECRET_EXIT)
    expect("Alt")
    local heart=entity(EntityType.ENTITY_MOMS_HEART,400,160,24)
    function heart:IsActiveEnemy() return true end
    heart.boss,heart.HitPoints=true,100
    local current=level.GetCurrentRoomIndex
    function level:GetCurrentRoomIndex() return G.ROOM_SECRET_EXIT_IDX end
    local encounter={heart}
    p=start(encounter)
    stage,alt,kind=6,true,R.ROOM_BOSS
    setClear(false)
    step(K.KEY_F8)
    encounter[1]=nil
    setClear(true)
    step()
    level.GetCurrentRoomIndex=current
    grid(97,GridEntityType.GRID_TRAPDOOR)
    expect("Descend")
    p=start()
    step(K.KEY_F9)
    stage=6
    grid(67,GridEntityType.GRID_ROCK_ALT2)
    assert(pulse(A.ACTION_BOMB,130)==1)
    p=start()
    stage,kind,p.owned,p.card=6,R.ROOM_BOSS,C.COLLECTIBLE_POLAROID,Card.CARD_FOOL
    assert(pulse(A.ACTION_PILLCARD,30)==1)
    gate(1,G.ROOM_SECRET_EXIT_IDX,R.ROOM_SECRET_EXIT,true)
    expect("Alt")
    p=start({light})
    stage,kind=8,R.ROOM_BOSS
    grid(67,GridEntityType.GRID_TRAPDOOR)
    step(K.KEY_F9)
    expect("Isaac] Light",K.KEY_F8)
    expect("Satan] Descend",K.KEY_F9)
    p=start()
    game.greed,level.GreedModeWave=true,8
    grid(67,GridEntityType.GRID_PRESSURE_PLATE,2)
    expect("Greed] Next wave",K.KEY_F8)
    level.GreedModeWave=10
    gate(3,97,R.ROOM_GREED_EXIT)
    expect("Greed] Greed exit")
    game.greed=false
    deal.Price=0
    p=start({deal})
    step(K.KEY_F9)
    p.character,p.items=PlayerType.PLAYER_ISAAC_B,8
    expect("Manual travel",K.KEY_F8)
    p.owned=C.COLLECTIBLE_BIRTHRIGHT
    expect("Passive")
    p.character=PlayerType.PLAYER_CAIN_B
    expect("Break down")
    -- Smoke-test the ten normal routes followed by a Greed wave.
    -- This checks startup and decision input, not whole-run completion.
    local checks=0
    for id=0,37 do
        if id~=PlayerType.PLAYER_BLACKJUDAS and id~=PlayerType.PLAYER_LAZARUS2
            and id~=PlayerType.PLAYER_THESOUL and id~=PlayerType.PLAYER_ESAU then
            p=start()
            p.character=id
            if id==PlayerType.PLAYER_THEFORGOTTEN_B then
                local soul=setmetatable({CanFly=true},{__index=p})
                function soul:GetPlayerType() return PlayerType.PLAYER_THESOUL_B end
                function soul:GetOtherTwin() return p end
                function p:GetOtherTwin() return soul end
                soul.ControllerIndex,p.ControllerIndex=0,0
            end
            gate(2,85,R.ROOM_BOSS)
            expect("] Boss",K.KEY_F8)
            for _=1,10 do
                expect("] Boss",K.KEY_F9)
                assert(input(A.ACTION_RIGHT)==1)
                checks=checks+1
            end
            game.greed,level.GreedModeWave=true,8
            doors={}
            grid(67,GridEntityType.GRID_PRESSURE_PLATE,2)
            expect("Greed] Next wave",K.KEY_F9)
            assert(input(A.ACTION_RIGHT)==1)
            checks=checks+1
            game.greed=false
        end
    end
    assert(checks==374)
    return {walls="pass",red="pass",donations="pass",sacrifice="pass",roles="pass",
        roomChoices="pass",routes="pass",target="pass",initialInputs=checks}
end
