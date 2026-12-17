local mod = RegisterMod("Cellar Pilot", 1)
local Nav = include("navigation")
local Combat = include("combat")
local World = include("world")
local Supplies = include("supplies")
local Routes = include("routes")
local Opportunities=include("opportunities")
local Obstacles=include("obstacles")
local Charge=include("charge")
local Forgotten=include("forgotten")
local Trace=include("trace")
local routeIndex,progress=1,{}
local game = Game()
local enabled, combatOnly, running = false, false, false
local graph, skipped, goalKey, since, bestDistance, fight
local held, pressed, owner, charging, twin
local status, noticeUntil = "", 0
local autoUse, request = true, nil
local bankModes={"Save","Spend","Off"}
local bankIndex=1

local function release()
    request,twin = nil,nil
    held, pressed, owner, charging = {}, {}, nil, nil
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
    Trace.close()
    running, enabled = false, false
    reset()
end

local function log(message)
    Isaac.DebugString("[Cellar Pilot] "..message)
end

local function selectGoal(map, seen, goals, doors, id, frame, state)
    local best, steps = nil, math.huge
    local available = {}
    local function reachable(g)
        if (skipped[g.key] or 0) > frame then return nil end
        return seen[Nav.index(map,g.x,g.y)]
    end
    for _, g in ipairs(goals) do
        local node = reachable(g)
        if node and not g.collect then available.exit=true end
        if node and g.variant==PickupVariant.PICKUP_HEART and
            (g.sub==HeartSubType.HEART_FULL or g.sub==HeartSubType.HEART_HALF
                or g.sub==HeartSubType.HEART_DOUBLEPACK or g.sub==HeartSubType.HEART_SCARED) then
            state.redAvailable=true
        end
        if node and (not best or g.rank < best.rank or (g.rank == best.rank and node.steps < steps)) then
            best, steps = g, node.steps
        end
    end
    for _, door in ipairs(doors) do
        if reachable(door) then available[#available+1] = door end
    end
    local rooms=graph
    if state.mirror then
        graph.mirror=graph.mirror or {}
        rooms=graph.mirror
    end
    available.busy=best and best.collect
    local route,tier,detour = Nav.chooseDoor(rooms,id,available,state)
    if route and (tier<0 or detour) and (not best or not best.collect) then return route end
    if not best and not route then return Nav.returnDoor(rooms,available,state) end
    return best or route
end

local function drive(mx,my,sx,sy,player,use)
    -- Navigation and aiming use world coordinates. The mirror reverses
    -- the horizontal input axis after the button callback.
    if game:GetRoom():IsMirrorWorld() then
        mx,sx=-mx,-sx
    end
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

-- A Found Soul companion appears in GetNumPlayers() but has no controller
-- of its own. Keep its input untouched and still check everyone else.
local function roster(first)
    local count,other=1,nil
    for i=1,game:GetNumPlayers()-1 do
        local actor=Isaac.GetPlayer(i)
        if actor.Variant==1 and actor.SubType==BabySubType.BABY_FOUND_SOUL
            and actor.ControllerIndex==first.ControllerIndex then
            if not progress.foundSoul then
                log("Found Soul companion")
                progress.foundSoul=true
            end
        else
            count,other=count+1,actor
        end
    end
    return count,other
end

local function update()
    if not enabled or game:IsPaused() then return release() end
    local player = Isaac.GetPlayer(0)
    local count,other=roster(player)
    local role=player:GetPlayerType()
    local soul
    twin=nil
    if role==PlayerType.PLAYER_THEFORGOTTEN_B or role==PlayerType.PLAYER_THESOUL_B then
        player,soul=Forgotten.pair(player,count,other)
        if not progress.loggedPair and (soul or count~=1) then
            local info="Forgotten first:"..role.." count:"..count
            if soul then
                local a,b=player.Position,soul.Position
                info=info.." 35:"..player.ControllerIndex.."/"..tostring(player.ControlsEnabled)
                    .." 40:"..soul.ControllerIndex.."/"..tostring(soul.ControlsEnabled)
                    .." distance:"..math.floor(math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2))
            end
            log(info)
            progress.loggedPair=true
        end
        -- The twin can appear a tick later than the first entity.
        if count==1 and not soul then return release() end
        if soul then twin=GetPtrHash(soul) end
    elseif count==2 and role==PlayerType.PLAYER_JACOB then
        if other:GetPlayerType()==PlayerType.PLAYER_ESAU and other.ControllerIndex==player.ControllerIndex then
            twin=GetPtrHash(other)
        end
    end
    if not player or (count~=1 and not twin) then
        enabled = false
        status, noticeUntil = "Solo only", game:GetFrameCount()+90
        return release()
    end
    local mover=soul or player
    if player:IsDead() or (soul and soul:IsDead()) or not mover.ControlsEnabled then return release() end
    local room, level = game:GetRoom(), game:GetLevel()
    local frame = game:GetFrameCount()
    local p = World.player(player)
    if soul then Forgotten.profile(p,soul,fight,frame) end
    -- Bomb placement is relative to the skeleton, not the moving soul.
    local items=autoUse and not p.detached
    local map, enemies, threats, goals, doors, state = World.scan(room,level,player,items,p,
        Routes.names[routeIndex],progress,fight,frame)
    local clear=not not state
    if combatOnly and clear then
        status = "Manual travel"
        return release()
    end
    local seen = Nav.reachable(map,p)
    if p.detached then
        local bone,sx,sy=Forgotten.recover(map,seen,p,enemies,frame,fight,clear)
        if bone then
            status="Recover skeleton"
            local mx,my=Combat.plan(map,seen,p,{},threats,bone,fight)
            return drive(mx,my,sx,sy,player)
        end
    end
    local goal
    if items then p.imminent=Supplies.imminent(player,p,threats) end
    if clear then
        if p.imminent then
            local use=Supplies.choose(player,p,room,state,enemies,threats,fight,frame)
            local mx,my=Combat.plan(map,seen,p,{},threats,nil,fight)
            status=use and "Guard" or "Dodge"
            return drive(mx,my,0,0,player,use)
        end
        if items then
            Obstacles.plan(state,map,seen,goals,doors,p)
            Supplies.prepare(room,state,goals)
        end
        goal = selectGoal(map,seen,goals,doors,state.index,frame,state)
        if #map.blasts>0 then
            goal={x=p.x,y=p.y,key="impact",label="Dodge impact",collect=true}
        end
        if items and #map.blasts==0 then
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
        goal=Nav.trapdoor(map,seen,p,goal,fight,frame)
        if goal then
            local node = seen[Nav.index(map,goal.x,goal.y)]
            local distance = node.steps*40+math.sqrt((goal.x-p.x)^2+(goal.y-p.y)^2)
            if goal.key ~= goalKey or distance < bestDistance-10 then
                goalKey, bestDistance, since = goal.key, distance, frame
            elseif frame-since > 100 then
                log("No progress on "..goal.key)
                -- Give optional rewards a bounded budget even if the room
                -- contains enough of them for earlier retries to expire.
                local travel=goal.id or not goal.collect
                skipped[goal.key],goalKey=travel and frame+20 or math.huge,nil
                return release()
            end
            if not goal.sx and goal~=fight.retreat then
                seen=Nav.bypass(map,seen,p,goal,fight,frame,frame-since>=36)
                node=seen[Nav.index(map,goal.x,goal.y)]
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
            if map.nearBomb or p.incoming or map.pursued or #threats>0 then
                status="Dodge"
                local mx,my=Combat.plan(map,seen,p,{},threats,nil,fight)
                return drive(mx,my,0,0,player)
            end
            status = Routes.blocked(state)
            if fight.reported~=status then
                local hints={}
                for _,d in ipairs(doors) do
                    local why=d.locked and "locked" or not seen[Nav.index(map,d.x,d.y)] and "blocked"
                        or (skipped[d.key] or 0)>frame and "retry" or "open"
                    hints[#hints+1]=d.label.."@"..d.id.." "..why
                end
                log(state.route.." stage "..state.stage.." room "..state.index.." HP "..p.hp.." / "..status
                    .." / doors "..table.concat(hints,", "))
                fight.reported=status
            end
            return drive(0,0,0,0,player)
        end
    else
        status = "Combat"
        -- Indestructible turrets remain active until the plates are down.
        -- Combat.plan still prioritizes a vulnerable enemy over this goal.
        if not combatOnly and next(map.plates) then
            goal=Nav.plate(map,seen,p,fight,frame)
            if not goal and #enemies==0 and map.pulses then
                goal,seen=Nav.pulsePlate(map,seen,p,fight,frame)
            end
            if not goal and #enemies==0 then
                if p.role.twins and twin then p.partnerHp=other:GetHearts()+other:GetSoulHearts() end
                goal=Obstacles.plate(map,seen,p,fight,frame)
            end
            if goal then status=goal.barrel and "Clear switch path" or "Switch" end
        end
    end
    local mx,my,sx,sy,escaping,target = Combat.plan(map,seen,p,enemies,threats,goal,fight)
    if goal and goal.sx and (goal.x-p.x)^2+(goal.y-p.y)^2<9^2 and p.vx^2+p.vy^2<2 then
        sx,sy=goal.sx,goal.sy
    end
    if escaping then status = "Break out" end
    if soul then
        sx,sy=Forgotten.throw(p,target,sx,sy,fight,frame)
        charging=nil
    else
        sx,sy,charging=Charge.input(p,charging,sx,sy,target,clear or (goal and goal.sx~=nil))
    end
    if charging and not escaping then status=charging.kind..(charging.release>0 and " fire" or " charge") end
    local use
    if not state and items then
        use=Supplies.choose(player,p,room,state,enemies,threats,fight,frame)
    end
    drive(mx,my,sx,sy,player,use)
end

mod:AddPriorityCallback(ModCallbacks.MC_INPUT_ACTION, CallbackPriority.EARLY,
    function(_, entity, hook, action)
        if not owner or held[action] == nil or not entity or game:IsPaused() then return end
        local who=GetPtrHash(entity)
        if who~=owner and (who~=twin or (request and action==request.action)) then return end
        if request and action==request.action then
            local actor=entity.ToPlayer and entity:ToPlayer() or entity
            if not Supplies.matches(actor,request) then return end
        end
        if hook == InputHook.GET_ACTION_VALUE then return held[action] and 1.0 or 0.0 end
        if hook == InputHook.IS_ACTION_PRESSED then return held[action] end
        if hook == InputHook.IS_ACTION_TRIGGERED then return pressed[action] end
    end)

mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, function(_,continued)
    Trace.close()
    bankIndex=1
    progress={floor=Opportunities.floor(continued),bank=bankModes[bankIndex]}
    reset()
    running, enabled = true, false
    status, noticeUntil = "F8 Auto / F7 Mode / F6 Items / F9 Route", game:GetFrameCount()+120
end)
mod:AddCallback(ModCallbacks.MC_POST_GAME_END, stop)
mod:AddCallback(ModCallbacks.MC_PRE_GAME_EXIT, stop)
mod:AddCallback(ModCallbacks.MC_POST_NEW_LEVEL, function()
    if progress.floor and progress.floor.devilOffered then progress.passedDevil=true end
    progress.floor=Opportunities.floor(false)
    reset()
end)
mod:AddCallback(ModCallbacks.MC_POST_NEW_ROOM, enterRoom)
mod:AddCallback(ModCallbacks.MC_POST_UPDATE, function()
    if not running then return end
    if Input.IsButtonTriggered(Keyboard.KEY_F8, 0) then
        Trace.close()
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
        local ok, err = pcall(function()
            update()
            if enabled and not game:IsPaused() then
                Trace.step(game,held,game:IsGreedMode() and "Greed" or Routes.names[routeIndex])
            end
        end)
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
