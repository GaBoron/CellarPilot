return function(setup,entity,pickup,step,input,move,room,level,status,travel)
    local A,K,R,G,V=ButtonAction,Keyboard,RoomType,GridEntityType,PickupVariant
    local p,items,rocks,doors,layout,grid,kind,stage
    function room:GetDoor(i) return doors[i] end
    function room:GetType() return kind end
    function room:GetGridEntity(i) return grid[i] end
    function level:GetStage() return stage end
    function level:GetRoomByIdx(i) return {SafeGridIndex=i,Data=layout[i]} end
    local function start()
        p,items,rocks=setup()
        doors,layout,grid,kind,stage={},{},{},R.ROOM_DEFAULT,2
        function p:GetNumCoins() return self.coins or 0 end
        function p:GetNumBombs() return self.bombs or 2 end
        function p:GetNumKeys() return self.keys or 0 end
    end
    local function gate(slot,id,t,open,sub)
        layout[id]={Type=t,Subtype=sub or 0}
        doors[slot]={Position=room:GetDoorSlotPosition(slot),TargetRoomIndex=id,TargetRoomType=t,
            open=open,IsOpen=function(self) return self.open end,IsLocked=function(self) return not self.open end}
    end
    local function tile(i,t,v)
        grid[i]={GetType=function() return t end,GetVariant=function() return v or 0 end}
        rocks[i]=t~=G.GRID_SPIKES
    end
    local function slot(variant)
        local e=entity(EntityType.ENTITY_SLOT,280,160,13)
        e.InitSeed,e.Variant=501,variant
        items[#items+1]=e
    end
    local function expect(label,key)
        step(key)
        assert(status():find(label,1,true),label.." expected, saw "..status())
    end
    local function run(frames,fn,running)
        for i=1,frames do
            step(not running and i==1 and K.KEY_F8 or nil)
            move(p.Size)
            if fn(i,p.Position.X,p.Position.Y) then return end
        end
        error("timeout "..status().." at "..p.Position.X..","..p.Position.Y)
    end
    -- NP1G XNHY: a red chest spawned spiders in a challenge room
    -- while the engine still reported IsClear and the exits were shut.
    start()
    stage,kind=3,R.ROOM_CHALLENGE
    p.Position.X,p.Position.Y=220,160
    items[1]=pickup(V.PICKUP_REDCHEST,240,200,802)
    expect("Red chest",K.KEY_F8)
    items[1]=nil
    step()
    assert(input(A.ACTION_LEFT)~=nil,"auto handed control back between waves")
    items[1]=entity(EntityType.ENTITY_SPIDER,340,160,8)
    items[1].HitPoints=8
    items[2]=pickup(V.PICKUP_REDCHEST,220,200,803)
    for _=1,6 do
        step()
        assert(input(A.ACTION_SHOOTRIGHT)==1,"ignored a live spider after clear")
        assert(not input(A.ACTION_BOMB),"spent a bomb during a chest ambush")
    end
    items[1],items[2]=nil,nil
    gate(2,85,R.ROOM_DEFAULT,true)
    run(125,function(_,x) return x>524 end,true)
    -- Horizontal firing has the same input transform as movement.
    start()
    local ordinary=room.IsMirrorWorld
    function room:IsMirrorWorld() return true end
    items[1]=entity(EntityType.ENTITY_SPIDER,220,160,8)
    items[1].HitPoints=6
    step(K.KEY_F8)
    assert(input(A.ACTION_SHOOTLEFT)==1 and input(A.ACTION_SHOOTRIGHT)==0,
        "unmirrored aim in mirror world")
    room.IsMirrorWorld=ordinary
    step()
    assert(input(A.ACTION_SHOOTRIGHT)==1,"mirror transform leaked into normal world")
    gate(2,85,R.ROOM_DEFAULT,true)
    for _=1,190 do step() end
    items[1].HitPoints=3
    for _=1,90 do step() end
    assert(input(A.ACTION_SHOOTRIGHT)==1,"abandoned a target still taking damage")
    for _=1,155 do step() end
    expect("Explore")
    for _,t in ipairs({R.ROOM_CURSE,R.ROOM_CHALLENGE}) do
        start()
        layout[84]={Type=kind}
        layout[85]={Type=R.ROOM_SECRET}
        layout[98]={Type=t,Subtype=1}
        local phase,bombs=0,0
        run(610,function(_,x,y)
            if input(A.ACTION_BOMB)==1 then
                bombs=bombs+1
                if phase==0 then
                    assert(x>495)
                    gate(2,85,R.ROOM_SECRET,true)
                    phase=1
                else
                    assert(phase==2 and y>260)
                    gate(3,98,t,true,1)
                    phase=3
                end
            end
            if phase==1 and x>524 then
                kind,doors,phase=R.ROOM_SECRET,{},2
                gate(0,84,R.ROOM_DEFAULT,true)
                travel(85,40,160)
            elseif phase==3 and y>284 then
                kind,doors,phase=t,{},4
                gate(1,85,R.ROOM_SECRET,true)
                gate(0,97,R.ROOM_DEFAULT,true)
                travel(98,280,240)
            elseif phase==4 then
                assert(x>36 and input(A.ACTION_BOMB)~=1)
                return y<36 and bombs==2
            end
        end)
    end
    -- 3L84 QCHR, Depths I. The observed sequence was default -> secret
    -- -> challenge -> secret -> curse -> secret -> curse every 8-9 frames.
    -- Include an unvisited room on the far side of the paid exit.
    start()
    p.bombs=0
    layout[84]={Type=R.ROOM_DEFAULT}
    gate(2,85,R.ROOM_SECRET,true)
    expect("Secret",K.KEY_F8)
    local function secret()
        kind,doors=R.ROOM_SECRET,{}
        gate(0,86,R.ROOM_CURSE,true)
        gate(1,72,R.ROOM_CHALLENGE,true)
        gate(3,84,R.ROOM_DEFAULT,true)
        travel(85,280,160)
    end
    secret()
    doors[0]=nil
    expect("Challenge")
    kind,doors=R.ROOM_CHALLENGE,{}
    gate(3,85,R.ROOM_SECRET,true)
    travel(72,280,260)
    expect("Secret")
    secret()
    expect("Curse")
    kind,doors=R.ROOM_CURSE,{}
    gate(0,87,R.ROOM_DEFAULT,true)
    gate(2,85,R.ROOM_SECRET,true)
    travel(86,520,160)
    expect("Secret")
    secret()
    p.Position.X=40
    run(190,function(_,x,y)
        assert(x>32 and y>32,"re-entered a completed side trip")
        return y>284
    end,true)
    start()
    gate(2,85,R.ROOM_ARCADE,false)
    expect("Replan",K.KEY_F8)
    p.coins=1
    expect("Arcade")
    run(180,function(_,x)
        assert(input(A.ACTION_BOMB)~=1)
        return x>524
    end,true)
    start()
    kind=R.ROOM_CURSE
    layout[85]={Type=R.ROOM_SECRET}
    expect("Replan",K.KEY_F8)
    start()
    gate(0,83,R.ROOM_CURSE,true)
    layout[96]={Type=R.ROOM_SECRET}
    p.health=10
    expect("Replan",K.KEY_F8)
    start()
    layout[85]={Type=R.ROOM_SUPERSECRET}
    gate(1,71,R.ROOM_BOSS,true)
    local bombs=0
    run(240,function(_,x)
        if input(A.ACTION_BOMB)==1 then
            bombs=bombs+1
            gate(2,85,R.ROOM_SUPERSECRET,true)
        end
        return bombs==1 and x>524
    end)
    for _,t in ipairs({G.GRID_ROCKT,G.GRID_ROCK_SS}) do
        start()
        tile(67,t)
        local spent,delay=0,nil
        run(390,function(frame,x,y)
            if input(A.ACTION_BOMB)==1 then
                spent=spent+1
                assert(not delay and (x-280)^2+(y-160)^2<60^2)
                p.bombs=2-spent
                delay=frame+47
            end
            if frame==delay then
                assert((x-280)^2+(y-160)^2>100^2,"failed to retreat")
                delay=nil
                if spent==(t==G.GRID_ROCKT and 1 or 2) then
                    grid[67],rocks[67]=nil,nil
                    items[1]=pickup(V.PICKUP_GRAB_BAG,280,160,3)
                end
            end
            return items[1] and (x-280)^2+(y-160)^2<19^2
        end)
    end
    -- Exercise the live bomb's repulsion as well as the delay. In the
    -- original input trace the player stopped steering six ticks after use.
    local function blastTrial(column,row,dx,dy,stoneChest)
        start()
        local x,y=column*40,row*40
        local i=row*15+column
        if stoneChest then
            items[1]=pickup(V.PICKUP_BOMBCHEST,x,y,521)
        else
            tile(i,G.GRID_ROCKT)
        end
        p.Position.X,p.Position.Y=x+dx*40,y+dy*40
        p.Velocity.X,p.Velocity.Y=-dx*2,-dy*2
        if dy==1 and column==7 then p.Velocity.X,p.Velocity.Y=3.5,1.45 end
        local bomb,deadline
        run(135,function(frame,px,py)
            if input(A.ACTION_BOMB)==1 then
                assert(not bomb,"second bomb while escaping")
                bomb=entity(EntityType.ENTITY_BOMB,px,py,10)
                items[#items+1]=bomb
                deadline=frame+42
            end
            if frame==deadline then
                local d=math.sqrt((px-bomb.Position.X)^2+(py-bomb.Position.Y)^2)
                assert(d>=110,"blast at "..column..","..row.." gap "..d)
                return true
            end
        end)
    end
    for _,c in ipairs({{7,4,-1,0},{7,4,0,1},{2,1,-1,0},{1,6,0,1},{13,2,0,-1},{12,7,1,0}}) do
        blastTrial(table.unpack(c))
    end
    blastTrial(7,4,-1,0,true)
    for _,fire in ipairs({false,true}) do
        start()
        if fire then
            items[1]=entity(EntityType.ENTITY_FIREPLACE,280,160,12)
            items[1].HitPoints=6
        else tile(67,G.GRID_POOP,3) end
        local cleared=false
        run(180,function(_,x,y)
            if not cleared and input(A.ACTION_SHOOTRIGHT)==1 and math.abs(y-160)<12 then
                assert(x<230)
                rocks[67],grid[67]=nil,nil
                items[1]=pickup(V.PICKUP_GRAB_BAG,280,160,33)
                items[1].SubType=SackSubType.SACK_BLACK
                cleared=true
            end
            return cleared and (x-280)^2+(y-160)^2<19^2
        end)
    end
    start()
    tile(73,G.GRID_POOP,0)
    expect("Replan",K.KEY_F8)
    tile(73,G.GRID_POOP,3)
    expect("Clear poop")
    start()
    items[1]=entity(EntityType.ENTITY_BOMB,100,160,10)
    run(50,function(_,x,y)
        assert(status():find("Dodge"),"idle by a live bomb")
        return (x-100)^2+(y-160)^2>100^2
    end)
    local function barrier(t)
        start()
        for row=1,7 do rocks[row*15+7]=true end
        tile(67,t)
        items[1]=pickup(V.PICKUP_GRAB_BAG,400,160,92)
    end
    barrier(G.GRID_LOCK)
    p.keys=1
    expect("Replan",K.KEY_F8)
    p.keys=2
    expect("Key block")
    barrier(G.GRID_ROCK)
    expect("Open path",K.KEY_F8)
    start()
    local trinket=pickup(V.PICKUP_TRINKET,320,160,10)
    items[1],trinket.SubType=trinket,TrinketType.TRINKET_CANCER
    expect("Trinket",K.KEY_F8)
    p.trinket=TrinketType.TRINKET_LUCKY_TOE
    expect("Upgrade trinket")
    p.trinket,trinket.SubType=trinket.SubType,p.trinket
    expect("Replan")
    start()
    slot(2)
    gate(2,85,R.ROOM_CHALLENGE,false,1)
    p.health,p.Damage,p.active,p.charged=3,5,CollectibleType.COLLECTIBLE_YUM_HEART,true
    local paid=false
    run(230,function(_,x,y)
        assert(input(A.ACTION_ITEM)~=1,"healed before entry")
        if not paid and (x-280)^2+(y-160)^2<22^2 then
            paid,p.health,doors[2].open=true,2,true
        end
        return paid and x>524
    end)
    kind,doors=R.ROOM_CHALLENGE,{}
    travel(85,40,160)
    step()
    assert(input(A.ACTION_ITEM)==1,"failed to recover inside challenge room")
    start()
    gate(2,85,R.ROOM_CHALLENGE,false,0)
    p.health=5
    items[1]=pickup(V.PICKUP_HEART,280,160,1)
    expect("Heal for challenge",K.KEY_F8)
    p.health,doors[2].open,items[1]=6,true,nil
    expect("Challenge")
    start()
    kind=R.ROOM_SHOP
    slot(8)
    p.coins=20
    expect("Replan",K.KEY_F8)
    p.coins=31
    expect("Donate coin")
    function Isaac.GetItemConfig()
        return {GetCollectible=function() return {Type=ItemType.ITEM_PASSIVE,Quality=4} end}
    end
    local offer=pickup(V.PICKUP_COLLECTIBLE,400,160,77)
    offer.Price,items[2],p.coins=15,offer,10
    expect("Replan")
    expect("Bank for item",K.KEY_F10)
    start()
    kind=R.ROOM_SHOP
    items[1]=entity(EntityType.ENTITY_SHOPKEEPER,280,160,10)
    p.bombs=1
    expect("Replan",K.KEY_F8)
    p.bombs=3
    expect("Shopkeeper")
    start()
    gate(1,GridRooms.ROOM_SECRET_EXIT_IDX,R.ROOM_SECRET_EXIT,false)
    p.health,p.keys,p.Damage=8,1,5
    expect("Replan",K.KEY_F8)
    p.keys=2
    expect("Alt")
    -- Simulate a solid entity below the collision grid. Continuing to
    -- press right or ignoring the only exit for 300 ticks both fail.
    start()
    gate(2,85,R.ROOM_BOSS,true)
    run(205,function(_,x,y)
        if x>173 and x<207 and math.abs(y-160)<24 then
            p.Position.X,p.Velocity.X=173,0
        end
        return x>524
    end)
    start()
    kind=R.ROOM_BOSS
    grid[67]={GetType=function() return G.GRID_TRAPDOOR end,GetVariant=function() return 0 end}
    gate(2,85,R.ROOM_DEFAULT,true)
    local phase=0
    run(390,function(_,x,y)
        if phase==0 then
            assert((x-280)^2+(y-160)^2>=20^2,"left before exploring")
            if x>524 then
                phase,kind,doors,grid=1,R.ROOM_DEFAULT,{},{}
                gate(0,84,R.ROOM_BOSS,true)
                items[1]=pickup(V.PICKUP_GRAB_BAG,300,160,54)
                travel(85,40,160)
            end
        elseif phase==1 and (x-300)^2+(y-160)^2<20^2 then
            phase,items[1]=2,nil
        elseif phase==2 and x<36 then
            phase,kind,doors=3,R.ROOM_BOSS,{}
            gate(2,85,R.ROOM_DEFAULT,true)
            grid[67]={GetType=function() return G.GRID_TRAPDOOR end,GetVariant=function() return 0 end}
            travel(84,520,160)
        end
        return phase==3 and (x-280)^2+(y-160)^2<20^2
    end)
    -- A north-door re-entry can keep a trapdoor shut indefinitely when
    -- standing on it. Model an opening delay after leaving the cover.
    for _,speed in ipairs({0.8,1.4}) do
        start()
        gate(3,97,R.ROOM_BOSS,true)
        expect("Boss",K.KEY_F8)
        travel(97,280,40)
        doors={}
        kind=R.ROOM_BOSS
        p.MoveSpeed=speed
        gate(1,84,R.ROOM_DEFAULT,true)
        grid[37]={GetType=function() return G.GRID_TRAPDOOR end,GetVariant=function() return 0 end}
        grid[35]={GetType=function() return G.GRID_TRAPDOOR end,GetVariant=function() return 1 end}
        local away,opened=0,false
        run(175,function(_,x,y)
            assert(y>32,"backed through the north door")
            assert((x-200)^2+(y-80)^2>24^2,"entered the wrong portal while waiting")
            if math.abs(x-280)>54 or y>134 then away=away+1 else away=0 end
            if away>=18 then opened=true end
            return opened and (x-280)^2+(y-80)^2<16^2
        end,true)
    end
    -- No remaining candidate from a cleared dead end. Revisit the known
    -- junction to see a newly open boss door. Never try the curse shortcut.
    for _,opens in ipairs({false,true}) do
        start()
        stage,p.health=3,2
        gate(3,97,R.ROOM_DEFAULT,true)
        gate(0,83,R.ROOM_CURSE,true)
        expect("Explore",K.KEY_F8)
        doors={}
        travel(97,520,160)
        gate(1,84,R.ROOM_DEFAULT,true)
        expect("Explore")
        doors={}
        travel(84,280,280)
        gate(3,97,R.ROOM_DEFAULT,true)
        gate(0,83,R.ROOM_CURSE,true)
        if opens then
            gate(2,85,R.ROOM_BOSS,true)
            expect("Boss")
            assert(input(A.ACTION_RIGHT)==1)
        else
            for _=1,80 do expect("Replan") end
            gate(2,85,R.ROOM_BOSS,true)
            expect("Boss")
            assert(input(A.ACTION_RIGHT)==1,"did not resume after a delayed door opening")
        end
    end
    for _,speed in ipairs({0.85,1,1.3}) do
        start()
        p.Position.X,p.Position.Y,p.MoveSpeed=156,123,speed
        for row=1,7 do
            for col=1,13 do
                if (row<=3 and col>=5) or (row>=4 and col<=4) then rocks[row*15+col]=true end
            end
        end
        tile(50,G.GRID_SPIKES)
        tile(64,G.GRID_SPIKES)
        items[1]=pickup(V.PICKUP_COIN,320,200,32)
        run(140,function(_,x,y)
            assert((x-200)^2+(y-120)^2>25^2 and (x-160)^2+(y-160)^2>25^2,"touched spikes")
            return (x-320)^2+(y-200)^2<18^2
        end)
    end
    -- Under Hush, a missing timed gate must not turn a blocked objective
    -- into a normal Womb II descent, even when already on the hatch.
    start()
    for _=1,5 do step(K.KEY_F9) end
    stage,kind=8,R.ROOM_BOSS
    p.Position.X,p.Position.Y=280,160
    grid[67]={GetType=function() return G.GRID_TRAPDOOR end,GetVariant=function() return 0 end}
    for frame=1,140 do
        expect("Check Hush",frame==1 and K.KEY_F8 or nil)
        assert(input(A.ACTION_LEFT)==0 and input(A.ACTION_DOWN)==0)
    end
    return {sides="pass",super="pass",rocks="pass",spikes="pass",trinkets="pass",sacks="pass",
        obstacles="pass",payments="pass",healthGates="pass",downpour="pass",backtrack="pass",
        trapdoor="pass",recheck="pass"}
end
