local mod = RegisterMod("Cellar Pilot", 1)
local Nav = include("navigation")
local Combat = include("combat")
local World = include("world")
local game = Game()
local enabled, combatOnly, running = false, false, false
local graph, skipped, goalKey, since, bestDistance, fight
local held, pressed, owner
local status, noticeUntil = "", 0

local function release()
    held, pressed, owner = {}, {}, nil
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

local function selectGoal(map, seen, goals, doors, id, frame)
    local best, score = nil, math.huge
    local function reachable(g)
        if (skipped[g.key] or 0) > frame then return nil end
        return seen[Nav.index(map,g.x,g.y)]
    end
    for _, g in ipairs(goals) do
        local node = reachable(g)
        if node then
            local cost = g.rank*100 + node.steps
            if cost < score then best, score = g, cost end
        end
    end
    local available = {}
    for _, door in ipairs(doors) do
        if reachable(door) then available[#available+1] = door end
    end
    local route = Nav.chooseDoor(graph,id,available)
    return best or route
end

local function drive(mx,my,sx,sy,player)
    local nextHeld = {
        [ButtonAction.ACTION_LEFT]=mx<0, [ButtonAction.ACTION_RIGHT]=mx>0,
        [ButtonAction.ACTION_UP]=my<0, [ButtonAction.ACTION_DOWN]=my>0,
        [ButtonAction.ACTION_SHOOTLEFT]=sx<0, [ButtonAction.ACTION_SHOOTRIGHT]=sx>0,
        [ButtonAction.ACTION_SHOOTUP]=sy<0, [ButtonAction.ACTION_SHOOTDOWN]=sy>0
    }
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
    local frame = game:GetFrameCount()
    local p = World.player(player)
    local map, enemies, threats, goals, doors = World.scan(room,level,player)
    local seen = Nav.reachable(map,p)
    local goal
    if room:IsClear() and #enemies == 0 then
        if combatOnly then
            status = "Manual travel"
            return release()
        end
        goal = selectGoal(map,seen,goals,doors,level:GetCurrentRoomDesc().SafeGridIndex,frame)
        if goal then
            local distance = math.sqrt((goal.x-p.x)^2+(goal.y-p.y)^2)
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
            if #threats == 0 then return release() end
        end
    else
        status = "Combat"
    end
    local mx,my,sx,sy = Combat.plan(map,seen,p,enemies,threats,goal,fight)
    if player:HasWeaponType(WeaponType.WEAPON_BRIMSTONE)
        or player:HasWeaponType(WeaponType.WEAPON_TECH_X)
        or player:HasWeaponType(WeaponType.WEAPON_MONSTROS_LUNGS) then
        local cycle = math.max(16,math.ceil((player.MaxFireDelay+1)*3.2)+2)
        if frame % cycle < 2 then sx,sy = 0,0 end
    end
    drive(mx,my,sx,sy,player)
end

mod:AddPriorityCallback(ModCallbacks.MC_INPUT_ACTION, CallbackPriority.EARLY,
    function(_, entity, hook, action)
        if not owner or held[action] == nil or not entity or GetPtrHash(entity) ~= owner
            or game:IsPaused() then return end
        if hook == InputHook.GET_ACTION_VALUE then return held[action] and 1.0 or 0.0 end
        if hook == InputHook.IS_ACTION_PRESSED then return held[action] end
        if hook == InputHook.IS_ACTION_TRIGGERED then return pressed[action] end
    end)

mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, function()
    reset()
    running, enabled = true, false
    status, noticeUntil = "F8 Auto / F7 Mode", game:GetFrameCount()+120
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
        Isaac.RenderText("Pilot ["..mode.."] "..status, 16, Isaac.GetScreenHeight()-21,
            0.65, 0.94, 1, 0.95)
    end
end)
reset()
