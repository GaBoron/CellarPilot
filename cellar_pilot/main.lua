local mod = RegisterMod("Cellar Pilot", 1)
local Nav = include("navigation")
local Combat = include("combat")
local World = include("world")
local Supplies = include("supplies")
local game = Game()
local enabled, combatOnly, running = false, false, false
local graph, skipped, goalKey, since, bestDistance, fight
local held, pressed, owner, chargeFrames
local status, noticeUntil = "", 0
local autoUse, request = true, nil

local function release()
    request = nil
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
    local route = Nav.chooseDoor(graph,id,available,state)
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
    if game:GetNumPlayers() ~= 1 then
        enabled = false
        status, noticeUntil = "Solo only", game:GetFrameCount()+90
        return release()
    end
    local player = Isaac.GetPlayer(0)
    if player:IsDead() or not player.ControlsEnabled then return release() end
    local room, level = game:GetRoom(), game:GetLevel()
    if combatOnly and room:IsClear() then
        status = "Manual travel"
        return release()
    end
    local frame = game:GetFrameCount()
    local p = World.player(player)
    local map, enemies, threats, goals, doors, state = World.scan(room,level,player,autoUse)
    local seen = Nav.reachable(map,p)
    local goal
    if room:IsClear() then
        if autoUse then Supplies.prepare(room,state,goals) end
        goal = selectGoal(map,seen,goals,doors,level:GetCurrentRoomDesc().SafeGridIndex,frame,state)
        if autoUse then
            state.goal=goal
            local use=Supplies.choose(player,p,room,state,enemies,threats,fight,frame)
            if use or frame<(fight.settle or 0) then
                status="Use"
                return drive(0,0,0,0,player,use)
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
            if goal.dx then
                local across = (p.x-goal.x)*goal.dy-(p.y-goal.y)*goal.dx
                local along = (p.x-goal.x)*goal.dx+(p.y-goal.y)*goal.dy
                if math.abs(across) < 13 and along > -15 then
                    return drive(goal.dx,goal.dy,0,0,player)
                end
            end
        else
            status = "Manual travel"
            return release()
        end
    else
        status = "Combat"
    end
    local mx,my,sx,sy,escaping = Combat.plan(map,seen,p,enemies,threats,goal,fight)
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
        if not owner or held[action] == nil or not entity or GetPtrHash(entity) ~= owner
            or game:IsPaused() then return end
        if request and action==request.action and not Supplies.matches(Isaac.GetPlayer(0),request) then
            return
        end
        if hook == InputHook.GET_ACTION_VALUE then return held[action] and 1.0 or 0.0 end
        if hook == InputHook.IS_ACTION_PRESSED then return held[action] end
        if hook == InputHook.IS_ACTION_TRIGGERED then return pressed[action] end
    end)

mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, function()
    reset()
    running, enabled = true, false
    status, noticeUntil = "F8 Auto / F7 Mode / F6 Items", game:GetFrameCount()+120
end)
mod:AddCallback(ModCallbacks.MC_POST_GAME_END, stop)
mod:AddCallback(ModCallbacks.MC_PRE_GAME_EXIT, stop)
mod:AddCallback(ModCallbacks.MC_POST_NEW_LEVEL, reset)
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
        mode=mode..(autoUse and "+Items" or "")
        Isaac.RenderText("Pilot ["..mode.."] "..status..note, 16, Isaac.GetScreenHeight()-21,
            0.65, 0.94, 1, 0.95)
    end
end)
reset()
