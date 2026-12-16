return function(setup,entity,step,input,move,travel,vec,distance)
    local A,T,K=ButtonAction,PlayerType,Keyboard
    local function pair(reverse,count)
        local body,soul,items,rocks=setup(reverse,count)
        body.ControllerIndex,soul.ControllerIndex=0,0
        body.ControlsEnabled,body.shield=false,true
        soul.CanFly=true
        function body:GetPlayerType() return T.PLAYER_THEFORGOTTEN_B end
        function soul:GetPlayerType() return T.PLAYER_THESOUL_B end
        function body:GetOtherTwin() return soul end
        function soul:GetOtherTwin() return body end
        function soul:GetHeldEntity() return self.carry and body or nil end
        return body,soul,items,rocks
    end

    for i=1,3 do
        local body,soul=pair(false,i==3 and 3 or 2)
        if i==1 then soul.ControllerIndex=1 end
        if i==2 then function soul:GetOtherTwin() return nil end end
        travel(true)
        step(K.KEY_F8)
        assert(input(A.ACTION_RIGHT,soul)==nil and input(A.ACTION_RIGHT,body)==nil)
    end

    -- Some hosts enumerate one player before its counterpart spawns.
    local body,soul=pair(true,1)
    local getTwin=soul.GetOtherTwin
    soul.GetOtherTwin=false
    travel(true)
    step(K.KEY_F8)
    assert(input(A.ACTION_RIGHT,soul)==nil)
    soul.GetOtherTwin=getTwin
    step()
    assert(input(A.ACTION_RIGHT,soul)==1)

    -- When contact fails, leave via the open door to reunite. Do not
    -- try to place a bomb or activate items while far from the skeleton.
    body,soul=pair()
    soul.Position=vec(320,160)
    body.active,body.charged=CollectibleType.COLLECTIBLE_WOODEN_NICKEL,true
    travel(true)
    step(K.KEY_F8)
    assert(input(A.ACTION_LEFT,soul)==1)
    for _=1,125 do
        step()
        assert(input(A.ACTION_ITEM,body)==nil)
    end
    assert(input(A.ACTION_RIGHT,soul)==1,"stuck looking for skeleton")

    -- Walk back to the stationary skeleton, then use the door. The body
    -- cannot move under its own power, even with controls disabled.
    for _,reverse in ipairs({false,true}) do
        local body,soul=pair(reverse)
        body.Position=vec(90,160)
        soul.Position=vec(310,160)
        travel(true)
        step(K.KEY_F8)
        assert(input(A.ACTION_LEFT,soul)==1 and input(A.ACTION_LEFT,body)==1)
        assert(input(A.ACTION_LEFT,{})==nil)
        soul.ControlsEnabled=false
        step()
        assert(input(A.ACTION_LEFT,soul)==nil)
        soul.ControlsEnabled=true
        for i=1,240 do
            step()
            move(soul.Size)
            if distance(body.Position,soul.Position)<16 then soul.carry=true end
            if soul.carry then body.Position=soul.Position end
            if soul.Position.X>521 then break end
        end
        assert(soul.carry and soul.Position.X>521,"did not recover and travel")
    end

    -- Flight comes from the soul, resources come from the body, even if
    -- the host happens to enumerate the soul first.
    local items,rocks
    body,soul,items,rocks=pair(true)
    for y=1,7 do rocks[y*15+6]="pit" end
    travel(true)
    step(K.KEY_F8)
    assert(input(A.ACTION_RIGHT,soul)==1,"failed to plan over a pit")
    body.active,body.charged=CollectibleType.COLLECTIBLE_WOODEN_NICKEL,true
    step()
    assert(input(A.ACTION_ITEM,body)==1 and input(A.ACTION_ITEM,soul)==nil)
    body.charged=false
    assert(input(A.ACTION_ITEM,body)==nil)

    -- Throw on line, stop pressing through the flight, then swing from
    -- the skeleton instead of aiming from the vulnerable soul.
    body,soul,items=pair()
    local e=entity(10,250,160,12)
    e.HitPoints=20
    items[1]=e
    step(K.KEY_F8)
    assert(input(A.ACTION_SHOOTRIGHT,soul)==1 and input(A.ACTION_SHOOTRIGHT,body)==1)
    body.Position=vec(285,160)
    step()
    assert(input(A.ACTION_SHOOTRIGHT,soul)==0)
    local swing=false
    for i=1,25 do
        step()
        if input(A.ACTION_SHOOTLEFT,body)==1 then swing=true end
    end
    assert(swing,"no independent skeleton swing")
    step(K.KEY_F8)
    assert(input(A.ACTION_LEFT,soul)==nil and input(A.ACTION_SHOOTLEFT,body)==nil)
    return {controllers="pass",travel="pass",throw="pass",inventory="pass"}
end
