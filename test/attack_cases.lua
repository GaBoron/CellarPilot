return function(setup,entity,step,axis,move,blocked,vec,distance)
    local W=WeaponType
    local function charge(weapon,short,live)
        local p,items=setup()
        function p:HasWeaponType(w) return w==weapon end
        function p:GetPlayerType() return short and PlayerType.PLAYER_AZAZEL or PlayerType.PLAYER_ISAAC end
        local e=entity(10,430,245,13)
        e.HitPoints=100
        items[1]=e
        local held,hits,dx,dy=0,0,0,0
        local required=live and 52 or weapon==W.WEAPON_KNIFE and 40 or 30
        REPENTOGON=live
        function p:GetWeapon()
            return {GetMaxCharge=function() return required end,GetCharge=function() return held end}
        end
        for i=1,360 do
            step(i==1 and Keyboard.KEY_F8 or nil)
            move(p.Size)
            local sx,sy=axis(5,4),axis(7,6)
            if sx~=0 or sy~=0 then
                held,dx,dy=held+1,sx,sy
            elseif held>0 then
                assert(held>=required,"early release at "..held)
                local x,y=e.Position.X-p.Position.X,e.Position.Y-p.Position.Y
                local d=x*dx+y*dy
                local reach=short and 125 or weapon==W.WEAPON_KNIFE and 170 or 900
                assert(d>0 and d<=reach+13 and math.abs(x*dy-y*dx)<22,"release missed")
                hits,held=hits+1,0
                if hits==2 then REPENTOGON=nil return end
                e.Position=vec(120,70)
            end
        end
        error("charge stalled "..weapon.." short="..tostring(short).." hits="..hits)
    end
    charge(W.WEAPON_BRIMSTONE,true,false)
    charge(W.WEAPON_BRIMSTONE,false,false)
    charge(W.WEAPON_KNIFE,false,false)
    charge(W.WEAPON_BRIMSTONE,true,true)

    local function boss(kind,size,x,y)
        local p,items=setup()
        local e=entity(kind,x,y,size)
        e.boss,e.HitPoints,e.InitSeed=true,150,700
        function e:IsActiveEnemy() return true end
        function e:GetSprite() return self end
        function e:GetAnimation() return self.animation end
        function e:GetFrame() return self.frame end
        function e:ToNPC() return self end
        items[1]=e
        return p,e
    end

    -- Aim at the player's position at launch, not at the beginning of
    -- the warning. Moving after launch alone is too late from a standstill.
    local function rush(kind,animation,px,py,dx,dy,speed,warning)
        local p,e=boss(kind,kind==EntityType.ENTITY_DINGLE and 26 or 16,px-160*dx,py-160*dy)
        p.Position=vec(px,py)
        local gap=math.huge
        for i=1,warning+math.ceil(205/speed) do
            if i==warning+1 then
                local scale=speed/distance(p.Position,e.Position)
                e.Velocity=vec((p.Position.X-e.Position.X)*scale,(p.Position.Y-e.Position.Y)*scale)
            end
            e.animation=i<=warning and "BeforeSlide" or animation
            e.frame=i<=warning and i-1 or i-warning-1
            step(i==1 and Keyboard.KEY_F8 or nil)
            move(p.Size)
            e.Position.X=e.Position.X+e.Velocity.X
            e.Position.Y=e.Position.Y+e.Velocity.Y
            gap=math.min(gap,distance(p.Position,e.Position)-p.Size-e.Size)
        end
        assert(gap>0,animation.." contact "..gap.." at "..px..","..py)
        return gap
    end
    local corner=11*math.pi/8
    local rushGap=math.min(
        rush(EntityType.ENTITY_DINGLE,"Slide",340,160,1,0,12,13),
        rush(EntityType.ENTITY_DINGLE,"Slide",220,43,-1,0,12,13),
        rush(EntityType.ENTITY_DINGLE,"Slide",280,240,0,1,12,13),
        rush(EntityType.ENTITY_DINGLE,"Slide",75,40,math.cos(corner),math.sin(corner),12,13),
        rush(EntityType.ENTITY_LARRYJR,"WalkHeadUp",280,80,0,-1,4,0))

    -- Unlike a straight dash, the detached twin keeps correcting course.
    do
        local p,e=boss(EntityType.ENTITY_GEMINI,16,180,160)
        p.Position=vec(300,160)
        e.Variant,e.animation=10,"Walk02"
        for i=1,100 do
            local scale=5/distance(p.Position,e.Position)
            e.Velocity.X=e.Velocity.X*0.9+(p.Position.X-e.Position.X)*scale*0.1
            e.Velocity.Y=e.Velocity.Y*0.9+(p.Position.Y-e.Position.Y)*scale*0.1
            e.frame=i
            step(i==1 and Keyboard.KEY_F8 or nil)
            move(p.Size)
            e.Position.X=e.Position.X+e.Velocity.X
            e.Position.Y=e.Position.Y+e.Velocity.Y
            assert(distance(p.Position,e.Position)>p.Size+e.Size,"caught by pursuing twin")
        end
    end

    -- An airborne boss may be untargetable, but the player must keep
    -- moving before the landing point is locked.
    do
        local p,e=boss(EntityType.ENTITY_MONSTRO,28,130,160)
        p.Position=vec(280,160)
        e.animation,e.State="JumpUp",NpcState.STATE_JUMP
        function e:IsVulnerableEnemy() return self.animation=="Walk" end
        for i=1,26 do
            if i==13 then
                e.animation="JumpDown"
                e.Position=vec(p.Position.X,p.Position.Y)
            end
            e.frame=i
            step(i==1 and Keyboard.KEY_F8 or nil)
            move(p.Size)
        end
        assert(distance(p.Position,e.Position)>p.Size+e.Size,"caught on landing")
        e.animation,e.State="Walk",NpcState.STATE_MOVE
        step()
        assert(axis(5,4)~=0 or axis(7,6)~=0,"did not resume attacking after the jump")
    end

    -- A closed Host opens only briefly after the player approaches.
    -- Pre-charge, line up, then release during that first opening.
    do
        local p,items=setup()
        function p:GetPlayerType() return PlayerType.PLAYER_AZAZEL end
        function p:HasWeaponType(w) return w==W.WEAPON_BRIMSTONE end
        p.Position=vec(93,240)
        local host=entity(EntityType.ENTITY_HOST,240,280,14)
        host.HitPoints,host.InitSeed=14,27
        function host:IsActiveEnemy() return true end
        function host:IsVulnerableEnemy() return self.open or false end
        items[1]=host
        local held,hit,dx,dy=0,false
        for i=1,90 do
            host.open=i>=76
            step(i==1 and Keyboard.KEY_F8 or nil)
            move(p.Size)
            local sx,sy=axis(5,4),axis(7,6)
            if sx~=0 or sy~=0 then
                held,dx,dy=held+1,sx,sy
            elseif held>=30 then
                local x,y=240-p.Position.X,280-p.Position.Y
                hit=host.open and x*dx+y*dy>0 and x*dx+y*dy<=139 and math.abs(x*dy-y*dx)<=21
                break
            end
        end
        assert(hit,"missed Host opening")
    end

    local function alcove(dx,dy)
        local p,items,rocks=setup()
        function p:HasWeaponType(w) return w==W.WEAPON_TEARS end
        function p:GetTearMovementInheritance() return vec(self.Velocity.X*0.5,self.Velocity.Y*0.5) end
        p.Position=vec(280-120*dx,160-120*dy)
        local e=entity(10,280,160,12)
        e.HitPoints=4
        items[1]=e
        for along=-1,1 do
            for side=-1,1 do
                if along==-1 or side~=0 then
                    rocks[67+along*(15*dy+dx)+side*(15*dx+dy)]=true
                end
            end
        end
        local last=-10
        for i=1,320 do
            step(i==1 and Keyboard.KEY_F8 or nil)
            move(p.Size)
            local sx,sy=axis(5,4),axis(7,6)
            if (sx~=0 or sy~=0) and i-last>=10 then
                last=i
                for t=1,26 do
                    local x=p.Position.X+t*(sx*10+p.Velocity.X*0.5)
                    local y=p.Position.Y+t*(sy*10+p.Velocity.Y*0.5)
                    if blocked(x,y) then break end
                    if distance(e.Position,vec(x,y))<17 then
                        assert(sx==-dx and sy==-dy)
                        e.HitPoints=e.HitPoints-1
                        break
                    end
                end
            end
            if e.HitPoints==0 then return end
        end
        error("alcove missed "..dx..","..dy)
    end
    alcove(1,0)
    alcove(-1,0)
    alcove(0,1)
    alcove(0,-1)
    do
        local p,items,rocks=setup()
        function p:GetPlayerType() return PlayerType.PLAYER_THELOST_B end
        function p:HasWeaponType(w) return w==W.WEAPON_TEARS end
        function p:GetTearMovementInheritance() return vec(0,0) end
        p.CanFly=true
        items[1]=entity(10,240,160,12)
        items[1].HitPoints=10
        rocks[64]=true
        step(Keyboard.KEY_F8)
        assert(axis(5,4)==1,"spectral shot blocked by a rock")
    end
    do
        local p,items=setup()
        items[1]=entity(10,240,160,12)
        items[1].HitPoints=10
        items[2]=entity(EntityType.ENTITY_MOVABLE_TNT,160,160,16)
        step(Keyboard.KEY_F8)
        assert(axis(5,4)==0,"shot into a nearby barrel")
        items[2].Position=vec(160,240)
        step()
        assert(axis(5,4)==1,"held fire after the barrel moved")
    end
    do
        local p,items=setup()
        items[1]=entity(EntityType.ENTITY_CONSTANT_STONE_SHOOTER,280,160,14)
        items[1].HitPoints=1
        items[1].IsActiveEnemy=function() return true end
        items[1].IsVulnerableEnemy=function() return false end
        local room=Game():GetRoom()
        local old=room.GetGridEntity
        local plates={}
        for _,i in ipairs({32,42,92,102}) do
            plates[i]={State=0,GetType=function() return GridEntityType.GRID_PRESSURE_PLATE end,
                GetVariant=function() return 0 end}
        end
        function room:GetGridEntity(i) return plates[i] end
        local left=4
        for t=1,600 do
            step(t==1 and Keyboard.KEY_F8 or nil)
            move(p.Size)
            for i,plate in pairs(plates) do
                if plate.State==0 and distance(p.Position,room:GetGridPosition(i))<12 then
                    left,plate.State=left-1,3
                end
            end
            if left==0 then break end
        end
        room.GetGridEntity=old
        assert(left==0,"missed pressure plates")
    end
    -- A switch behind a single entrance. Test the actual input reaching
    -- the obstacle, then remove it and require contact with the switch.
    for _,kind in ipairs({"grid","movable","timed","fragile","bypass"}) do
        local p,items,rocks=setup()
        local room=Game():GetRoom()
        local old=room.GetGridEntity
        local G=GridEntityType
        local plate={State=0,GetType=function() return G.GRID_PRESSURE_PLATE end,
            GetVariant=function() return 0 end}
        local block={State=0,GetType=function() return kind=="timed" and G.GRID_SPIKES_ONOFF or G.GRID_TNT end}
        local opened=false
        for y=1,7 do rocks[y*15+8]=true end
        if kind=="bypass" then rocks[3*15+8]=nil end
        if kind=="timed" then rocks[68]=nil end
        if kind=="fragile" then
            p.health=1
            for x=1,7 do items[x]=entity(EntityType.ENTITY_MOVABLE_TNT,x*40,120,12) end
        end
        if kind=="movable" then
            rocks[68],block=nil,nil
            items[1]=entity(EntityType.ENTITY_MOVABLE_TNT,320,160,12)
        end
        function room:GetGridEntity(i)
            if i==71 then return plate end
            if i==68 and not opened then return block end
        end
        for t=1,360 do
            if kind=="timed" then block.State=(t-1)%120>=60 and 1 or 0 end
            step(t==1 and Keyboard.KEY_F8 or nil)
            if axis(5,4)>0 then
                assert(kind=="grid" or kind=="movable","unsafe or unnecessary TNT shot")
                assert(p.Position.X<=211 and math.abs(p.Position.Y-160)<10)
                opened,items[1],rocks[68]=true,nil,nil
            end
            move(p.Size)
            if kind=="timed" and math.abs(p.Position.X-320)<20 then
                assert(block.State==1,"walked onto raised spikes")
            end
            if distance(p.Position,room:GetGridPosition(71))<12 then break end
        end
        room.GetGridEntity=old
        if kind~="fragile" then
            assert(distance(p.Position,room:GetGridPosition(71))<12,"blocked plate: "..kind)
        end
    end
    local clearance=math.huge
    local slow=math.huge
    for i=0,23 do
        local p,items=setup()
        if i<8 then p.MoveSpeed=1.25 end
        local angle=i*math.pi/4
        local speed=i<16 and 5 or 3.5
        local x,y=math.cos(angle)*speed,math.sin(angle)*speed
        p.Position=vec(280,160)
        local ticks=i<16 and 30 or 36
        local b=entity(EntityType.ENTITY_PROJECTILE,280-x*ticks,160-y*ticks,6)
        b.Velocity=vec(x,y)
        b.Height,b.FallingSpeed,b.FallingAccel=-ticks*(0.15*(ticks+1)-3.1)+0.01,-3.1,0.3
        b.ProjectileFlags=ProjectileFlags.EXPLODE
        items[1]=b
        for j=1,ticks do
            step(j==1 and Keyboard.KEY_F8 or nil)
            move(p.Size)
            b.Position.X,b.Position.Y=b.Position.X+x,b.Position.Y+y
            b.FallingSpeed=b.FallingSpeed+b.FallingAccel
            b.Height=b.Height+b.FallingSpeed
        end
        local d=distance(b.Position,p.Position)
        if i<8 or i>=16 then
            assert(d>=98,"caught in landing "..i.." distance "..d)
            clearance=math.min(clearance,d)
        else
            -- At base speed from rest this impact cannot be cleared in
            -- 30 frames. Check how much of the possible escape was used.
            local maxTravel=4.2*(30-(1-0.88^30)/0.12)
            assert(d>maxTravel*0.9,"stopped in the blast at "..d)
            slow=math.min(slow,d)
        end
    end
    return {charges="pass",hosts="pass",alcoves="pass",switches="pass",spectral="pass",tnt="pass",
        rushGap=math.floor(rushGap),explosions=16,minDistance=math.floor(clearance),
        baseSpeedDistance=math.floor(slow)}
end
