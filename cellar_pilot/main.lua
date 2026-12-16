local mod = RegisterMod("Cellar Pilot", 1)
local Nav = include("navigation")
local Combat = include("combat")
local World = include("world")
local Supplies = include("supplies")
local Routes = include("routes")
local Opportunities=include("opportunities")
local Obstacles=include("obstacles")
local routeIndex,progress=1,{}
local game = Game()
local enabled, combatOnly, running = false, false, false
local graph, skipped, goalKey, since, bestDistance, fight
local held, pressed, owner, chargeFrames, twin
local status, noticeUntil = "", 0
local autoUse, request = true, nil
local bankModes={"Save","Spend","Off"}
local bankIndex=1

local function release()
    request,twin = nil,nil
    held, pressed, owner, chargeFrames = {}, {}, nil, 0
end

local function enterRoom()
    release()
    skipped, goalKey, fight = {}, nil, {}
end

local function reset()
    graph = {}
    enterRoom()
end

local function stop()
    running, enabled = false, false
    reset()
end

local function log(message)
    Isaac.DebugString("[Cellar Pilot] "..message)
end

local function selectGoal(map, seen, goals, doors, id, frame, state)
    local best, steps = nil, math.huge
    local function reachable(g)
        if (skipped[g.key] or 0) > frame then return nil end
        return seen[Nav.index(map,g.x,g.y)]
    end
    for _, g in ipairs(goals) do
        local node = reachable(g)
        if node and g.variant==PickupVariant.PICKUP_HEART and
            (g.sub==HeartSubType.HEART_FULL or g.sub==HeartSubType.HEART_HALF
                or g.sub==HeartSubType.HEART_DOUBLEPACK or g.sub==HeartSubType.HEART_SCARED) then
            state.redAvailable=true
        end
        if node and (not best or g.rank < best.rank or (g.rank == best.rank and node.steps < steps)) then
            best, steps = g, node.steps
        end
    end
    local available = {}
    for _, door in ipairs(doors) do
        if reachable(door) then available[#available+1] = door end
    end
    local rooms=graph
    if state.mirror then
        graph.mirror=graph.mirror or {}
        rooms=graph.mirror
    end
    available.exit=best and not best.collect
    local route,tier = Nav.chooseDoor(rooms,id,available,state)
    if route and tier<0 and (not best or not best.collect) then return route end
    if not best and not route and state.room~=RoomType.ROOM_DEFAULT and state.room~=RoomType.ROOM_BOSS then
        for _,door in ipairs(available) do
            if rooms[door.id] and not door.locked then return door end
        end
    end
    return best or route
end

local function drive(mx,my,sx,sy,player,use)
    local nextHeld = {
        [ButtonAction.ACTION_LEFT]=mx<0, [ButtonAction.ACTION_RIGHT]=mx>0,
        [ButtonAction.ACTION_UP]=my<0, [ButtonAction.ACTION_DOWN]=my>0,
        [ButtonAction.ACTION_SHOOTLEFT]=sx<0, [ButtonAction.ACTION_SHOOTRIGHT]=sx>0,
        [ButtonAction.ACTION_SHOOTUP]=sy<0, [ButtonAction.ACTION_SHOOTDOWN]=sy>0
    }
    request=use
    if use then
        nextHeld[use.action]=true
        local note=use.source.." "..use.id.." / "..use.kind
        log("Request "..note)
        fight.note, fight.noteUntil=note,game:GetFrameCount()+35
    end
    for action, down in pairs(nextHeld) do
        pressed[action] = down and not held[action]
    end
    held, owner = nextHeld, GetPtrHash(player)
end

local function update()
    if not enabled or game:IsPaused() then return release() end
    local player = Isaac.GetPlayer(0)
    twin=nil
    if game:GetNumPlayers()==2 and player:GetPlayerType()==PlayerType.PLAYER_JACOB then
        local other=Isaac.GetPlayer(1)
        if other:GetPlayerType()==PlayerType.PLAYER_ESAU and other.ControllerIndex==player.ControllerIndex then
            twin=GetPtrHash(other)
        end
    end
    if game:GetNumPlayers() ~= 1 and not twin then
        enabled = false
        status, noticeUntil = "Solo only", game:GetFrameCount()+90
        return release()
    end
    if player:IsDead() or not player.ControlsEnabled then return release() end
    local room, level = game:GetRoom(), game:GetLevel()
    if combatOnly and room:IsClear() then
        status = "Manual travel"
        return release()
    end
    local frame = game:GetFrameCount()
    local p = World.player(player)
    local map, enemies, threats, goals, doors, state = World.scan(room,level,player,autoUse,p,
        Routes.names[routeIndex],progress)
    local seen = Nav.reachable(map,p)
    local goal
    if room:IsClear() then
        if autoUse then
            Obstacles.plan(state,map,seen,goals,doors,p)
            Supplies.prepare(room,state,goals)
        end
        goal = selectGoal(map,seen,goals,doors,state.index,frame,state)
        if autoUse then
            local action,failed
            local planned=goal
            goal,action,failed=Opportunities.act(state,p,goal,map,goals,fight,frame)
            if failed then skipped[planned.key]=frame+300 end
            if action then
                status=goal.label
                return drive(0,0,0,0,player,action)
            end
            state.goal=goal
            if goal~=fight.retreat or not goal then
                local use=Supplies.choose(player,p,room,state,enemies,threats,fight,frame)
                if use or frame<(fight.settle or 0) then
                    status="Use"
                    return drive(0,0,0,0,player,use)
                end
            end
        end
        -- Some hazards remain active indefinitely after the doors open.
        -- Avoid them on the way out without treating them as combat targets.
        enemies = {}
        local replan = false
        for _, other in ipairs(goals) do
            if goal and other ~= goal and (other.protect or (goal.collect and not other.collect)) then
                map.cells[Nav.index(map,other.x,other.y)] = nil
                replan = true
            end
        end
        if replan then
            seen = Nav.reachable(map,p)
            if not seen[Nav.index(map,goal.x,goal.y)] then
                skipped[goal.key] = frame+300
                return release()
            end
        end
        if goal then
            local node = seen[Nav.index(map,goal.x,goal.y)]
            local distance = node.steps*40+math.sqrt((goal.x-p.x)^2+(goal.y-p.y)^2)
            if goal.key ~= goalKey or distance < bestDistance-10 then
                goalKey, bestDistance, since = goal.key, distance, frame
            elseif frame-since > 100 then
                log("No progress on "..goal.key)
                skipped[goal.key], goalKey = frame+300, nil
                return release()
            end
            status = goal.label
            local crossX,crossY=Nav.cross(map,node,p,fight)
            if crossX then
                status="Spike gap"
                return drive(crossX,crossY,0,0,player)
            end
            if goal.dx then
                local across = (p.x-goal.x)*goal.dy-(p.y-goal.y)*goal.dx
                local along = (p.x-goal.x)*goal.dx+(p.y-goal.y)*goal.dy
                if math.abs(across) < 13 and along > -15 then
                    return drive(goal.dx,goal.dy,0,0,player)
                end
            end
        else
            status = Routes.blocked(state)
            if fight.reported~=status then
                log(state.route.." stage "..state.stage.." room "..state.index.." HP "..p.hp.." / "..status)
                fight.reported=status
            end
            return release()
        end
    else
        status = "Combat"
        if not combatOnly and #enemies==0 then
            fight.plates=fight.plates or {}
            for i,c in pairs(map.plates) do
                if (p.x-c.x)^2+(p.y-c.y)^2<10^2 then fight.plates[i]=frame+120 end
                if seen[i] and frame>=(fight.plates[i] or 0) then
                    goal,status=c,"Switch"
                    break
                end
            end
        end
    end
    local mx,my,sx,sy,escaping = Combat.plan(map,seen,p,enemies,threats,goal,fight)
    if goal and goal.sx and (goal.x-p.x)^2+(goal.y-p.y)^2<9^2 and p.vx^2+p.vy^2<2 then
        sx,sy=goal.sx,goal.sy
    end
    if escaping then status = "Break out" end
    if (sx ~= 0 or sy ~= 0) and (player:HasWeaponType(WeaponType.WEAPON_BRIMSTONE)
        or player:HasWeaponType(WeaponType.WEAPON_TECH_X)
        or player:HasWeaponType(WeaponType.WEAPON_MONSTROS_LUNGS)) then
        -- Start a full charge when a target appears, independent of room age.
        local cycle = math.max(16,math.ceil((player.MaxFireDelay+1)*3.2)+2)
        if chargeFrames >= cycle-2 then sx,sy = 0,0 end
        chargeFrames = (chargeFrames+1) % cycle
    else
        chargeFrames = 0
    end
    local use
    if not state and autoUse then
        use=Supplies.choose(player,p,room,state,enemies,threats,fight,frame)
    end
    drive(mx,my,sx,sy,player,use)
end

mod:AddPriorityCallback(ModCallbacks.MC_INPUT_ACTION, CallbackPriority.EARLY,
    function(_, entity, hook, action)
        if not owner or held[action] == nil or not entity or game:IsPaused() then return end
        local who=GetPtrHash(entity)
        if who~=owner and (who~=twin or (request and action==request.action)) then return end
        if request and action==request.action and not Supplies.matches(Isaac.GetPlayer(0),request) then
            return
        end
        if hook == InputHook.GET_ACTION_VALUE then return held[action] and 1.0 or 0.0 end
        if hook == InputHook.IS_ACTION_PRESSED then return held[action] end
        if hook == InputHook.IS_ACTION_TRIGGERED then return pressed[action] end
    end)

mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, function(_,continued)
    bankIndex=1
    progress={floor=Opportunities.floor(continued),bank=bankModes[bankIndex]}
    reset()
    running, enabled = true, false
    status, noticeUntil = "F8 Auto / F7 Mode / F6 Items / F9 Route", game:GetFrameCount()+120
end)
mod:AddCallback(ModCallbacks.MC_POST_GAME_END, stop)
mod:AddCallback(ModCallbacks.MC_PRE_GAME_EXIT, stop)
mod:AddCallback(ModCallbacks.MC_POST_NEW_LEVEL, function()
    progress.floor=Opportunities.floor(false)
    reset()
end)
mod:AddCallback(ModCallbacks.MC_POST_NEW_ROOM, enterRoom)
mod:AddCallback(ModCallbacks.MC_POST_UPDATE, function()
    if not running then return end
    if Input.IsButtonTriggered(Keyboard.KEY_F8, 0) then
        enabled = not enabled
        reset()
        status, noticeUntil = enabled and "On" or "Off", game:GetFrameCount()+75
        log(status)
    end
    if Input.IsButtonTriggered(Keyboard.KEY_F7, 0) then
        combatOnly = not combatOnly
        release()
        noticeUntil = game:GetFrameCount()+75
        status = enabled and "On" or "Off"
    end
    if Input.IsButtonTriggered(Keyboard.KEY_F6, 0) then
        autoUse=not autoUse
        release()
        status,noticeUntil=enabled and "On" or "Off",game:GetFrameCount()+75
    end
    if Input.IsButtonTriggered(Keyboard.KEY_F9,0) then
        routeIndex=routeIndex%#Routes.names+1
        enterRoom()
        status,noticeUntil="Route",game:GetFrameCount()+100
        log("Route "..Routes.names[routeIndex])
    end
    if Input.IsButtonTriggered(Keyboard.KEY_F10,0) then
        bankIndex=bankIndex%#bankModes+1
        progress.bank=bankModes[bankIndex]
        fight.bankUntil=game:GetFrameCount()+100
        noticeUntil=fight.bankUntil
        log("Donation machine "..progress.bank)
    end
    if (not enabled or not autoUse or combatOnly) and game:GetRoom():GetType()==RoomType.ROOM_SACRIFICE then
        progress.floor.unknown=true
    end
    if enabled then
        local ok, err = pcall(update)
        if not ok then
            enabled = false
            release()
            status, noticeUntil = "Off - see log", game:GetFrameCount()+150
            log(tostring(err))
        end
    end
end)
mod:AddCallback(ModCallbacks.MC_POST_RENDER, function()
    if running and (enabled or game:GetFrameCount() < noticeUntil) then
        local mode = combatOnly and "Fight" or "Auto"
        local note=enabled and autoUse and game:GetFrameCount()<(fight.noteUntil or 0)
            and " / "..fight.note or ""
        if game:GetFrameCount()<(fight.bankUntil or 0) then note=" / Bank "..progress.bank end
        mode=mode..(autoUse and "+Items" or "").." / "..(game:IsGreedMode() and "Greed" or Routes.names[routeIndex])
        Isaac.RenderText("Pilot ["..mode.."] "..status..note, 16, Isaac.GetScreenHeight()-21,
            0.65, 0.94, 1, 0.95)
    end
end)
reset()
