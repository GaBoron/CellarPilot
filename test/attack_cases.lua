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
    local clearance=math.huge
    for i=0,7 do
        local p,items=setup()
        local angle=i*math.pi/4
        local x,y=math.cos(angle)*5,math.sin(angle)*5
        p.Position=vec(280,160)
        local b=entity(EntityType.ENTITY_PROJECTILE,280-x*30,160-y*30,6)
        b.Velocity=vec(x,y)
        b.Height,b.FallingSpeed,b.FallingAccel=-46.5,-3.1,0.3
        b.ProjectileFlags=ProjectileFlags.EXPLODE
        items[1]=b
        for j=1,30 do
            step(j==1 and Keyboard.KEY_F8 or nil)
            move(p.Size)
            b.Position.X,b.Position.Y=b.Position.X+x,b.Position.Y+y
            b.FallingSpeed=b.FallingSpeed+b.FallingAccel
            b.Height=b.Height+b.FallingSpeed
        end
        local d=distance(b.Position,p.Position)
        assert(d>=98,"caught in landing "..i.." distance "..d)
        clearance=math.min(clearance,d)
    end
    return {charges="pass",hosts="pass",alcoves="pass",explosions=8,minDistance=math.floor(clearance)}
end
