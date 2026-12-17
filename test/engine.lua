-- Appended only in the isolated REPENTOGON test installation, after queue.
do
    local replay=queue.replay
    local function event(line)
        -- Reference sessions, even those with a coincidentally matching
        -- seed, never supply a launch, begin or result to the matrix.
        if replay and (line:match("^launch ") or line:match("^begin ") or line:match("^result ")) then
            line="replay "..line
        end
        Isaac.DebugString("[PilotLab] "..line)
    end
    local active=false
    local index,pending,frames=1,false,0
    local restart,checkpoint,checkRoom,proof,cleared,lastRoom,stage,roomTime,clearSince,signature
    local visitedCells,visitedGoals
    local priorRoom,shuttles,priorHp
    local rawSlot,confirmed,selected=-1,false,false
    local audited={}
    local function profile()
        event("profile "..rawSlot)
        if not selected then event("unselected") end
    end
    local function abort(reason)
        if not queue[index] then return end
        active,pending,restart=false,false,false
        index=#queue+1
        event("abort "..reason)
    end
    if not REPENTOGON or not Isaac.StartNewGame or not ModCallbacks.MC_POST_SAVESLOT_LOAD then
        abort("engine")
        return
    end
    event("ready "..#queue)
    local function matchesProfile()
        if not selected or rawSlot~=1 then return false end
        local data=Isaac.GetPersistentGameData()
        if not data:Unlocked(29) then return false end
        for _,flag in ipairs(queue.requiredUnlocks or {}) do
            if not data:Unlocked(flag) then
                event("missing unlock "..flag)
                return false
            end
        end
        return true
    end
    local function start()
        local job=queue[index]
        if not job then event("finish") return end
        if queue.menuSlot1 and not matchesProfile() then return abort("profile before start") end
        pending=true
        event("launch "..table.concat(job," "))
        Isaac.StartNewGame(job[1],0,job[2]==12 and Difficulty.DIFFICULTY_GREEDIER or Difficulty.DIFFICULTY_HARD,
            job[3],true)
    end
    -- Slot previews also invoke this callback. The API maps raw slot 0
    -- to logical slot 1, so only accept a selection after our one pulse.
    mod:AddCallback(ModCallbacks.MC_POST_SAVESLOT_LOAD,function(_,slot,isSelected,raw)
        rawSlot=raw or -1
        if queue.menuSlot1 then event("menu slot "..rawSlot.." selected "..tostring(isSelected)) end
        selected=confirmed and isSelected==true and rawSlot==1 and slot==1
        if active then profile() end
        if queue.menuSlot1 and confirmed and not selected then abort("unexpected slot "..rawSlot) end
    end)
    if queue.menuSlot1 then
        local M=MainMenuType
        if not M or not MenuManager or not SaveMenu or not Isaac.WorldToMenuPosition
            or not MenuManager.SetViewPosition or not MenuManager.GetViewPosition
            or not MenuManager.GetActiveMenu or not MenuManager.SetActiveMenu
            or not SaveMenu.IsDeleteActive or not SaveMenu.GetSelectedElement
            or not ModCallbacks.MC_MENU_INPUT_ACTION or not ModCallbacks.MC_MAIN_MENU_RENDER then
            abort("menu API")
            return
        end
        local ticks,settled,loaded=0,0,0
        local target,confirmFrame,title,natural
        local polled={}
        local function safeSelection()
            return MenuManager.GetActiveMenu()==M.SAVES and SaveMenu.IsDeleteActive()==false
                and SaveMenu.GetSelectedElement()==0
        end
        mod:AddCallback(ModCallbacks.MC_MENU_INPUT_ACTION,function(_,_,hook,action)
            if not queue[index] or selected or action~=ButtonAction.ACTION_MENUCONFIRM then return end
            local view=MenuManager.GetActiveMenu()
            local key=view.."/"..hook
            if not polled[key] then
                event("menu input "..key.." tick "..ticks)
                polled[key]=true
            end
            local value=hook==InputHook.GET_ACTION_VALUE and 1 or true
            if not target and ticks>=60 and ticks<64 and view==M.TITLE then
                if not title then title=true event("menu title") end
                return value
            end
            if settled<90 then return end
            -- Rendering can poll before the next logic tick. Keep one short
            -- pulse behind the live slot and delete-state checks.
            if confirmed then
                if ticks-confirmFrame<4 and safeSelection() then return value end
                return
            end
            if not safeSelection() then
                abort("unsafe selection")
                return false
            end
            confirmed,confirmFrame=true,ticks
            event("menu confirm 1")
            return value
        end)
        mod:AddCallback(ModCallbacks.MC_MAIN_MENU_RENDER,function()
            if index>1 or not queue[index] or pending or active then return end
            ticks=ticks+1
            if ticks>600 then return abort("menu timeout") end
            local menu=MenuManager.GetActiveMenu()
            if ticks%30==0 then event("menu tick "..ticks.." view "..menu.." slot "..rawSlot) end
            if ticks%60==0 and SaveMenu.GetSaveSelectMenuSprite then
                local sprite=SaveMenu.GetSaveSelectMenuSprite()
                local pos=Isaac.WorldToMenuPosition(M.SAVES,Vector(0,0))
                event("menu state "..sprite:GetAnimation().." "..sprite:GetFrame().." offset "..pos.X..","..pos.Y..
                    " mask "..MenuManager.GetInputMask().." selected "..SaveMenu.GetSelectedElement())
            end
            if not target then
                if queue.localKeys and ticks==60 and menu==M.TITLE then event("menu key title") end
                if queue.localKeys and ticks<180 then return end
                if ticks<90 then return end
                if menu~=M.TITLE and menu~=M.SAVES then return abort("unexpected title "..tostring(menu)) end
                if menu==M.SAVES then
                    natural,target=true,MenuManager.GetViewPosition()
                    event("menu reached saves")
                    return
                end
                -- SetActiveMenu changes the index only in 1.1.2g. The
                -- difference of the two projections is the view offset.
                local zero=Vector(0,0)
                target=MenuManager.GetViewPosition()+Isaac.WorldToMenuPosition(M.TITLE,zero)
                    -Isaac.WorldToMenuPosition(M.SAVES,zero)
                MenuManager.SetActiveMenu(M.SAVES)
                MenuManager.SetViewPosition(target)
                event("menu saves")
                return
            end
            if confirmed then
                if queue.localKeys and not selected and rawSlot==0 and ticks-confirmFrame==65
                    and safeSelection() then event("menu key save") end
                if selected and menu==M.GAME then
                    loaded=loaded+1
                    if loaded==30 then start() end
                else
                    loaded=0
                end
                return
            end
            if not safeSelection() then return abort("slot 1 not selected or delete active") end
            local view=MenuManager.GetViewPosition()
            if math.abs(view.X-target.X)>1 or math.abs(view.Y-target.Y)>1 then
                settled=0
            else
                settled=settled+1
            end
            if natural then target=view end
        end)
    end
    local function finish(reason)
        if not active then return end
        if replay then Trace.close() end
        event(table.concat({"result",queue[index][3],reason,frames,checkpoint or "-"}," "))
        active=false
        index=index+1
        if not queue[index] then event("finish") else restart=true end
    end
    -- An input request alone doesn't prove that the game accepted it.
    -- Log only callbacks from the requesting player and slot. A pill
    -- request uses a colour, but its callback reports the actual effect.
    local confirmedRequest
    local function used(source,id,player)
        if not active or not request or request==confirmedRequest or not player
            or GetPtrHash(player)~=owner or request.source~=source then return end
        if source~="Pill" and request.id~=id then return end
        confirmedRequest=request
        event(table.concat({"used",source,request.id,id,frames}," "))
    end
    mod:AddCallback(ModCallbacks.MC_USE_ITEM,function(_,id,_,player,_,slot)
        if slot==ActiveSlot.SLOT_PRIMARY then used("Item",id,player)
        elseif slot==ActiveSlot.SLOT_POCKET then used("Pocket",id,player) end
    end)
    mod:AddCallback(ModCallbacks.MC_USE_CARD,function(_,id,player) used("Card",id,player) end)
    mod:AddCallback(ModCallbacks.MC_USE_PILL,function(_,id,player) used("Pill",id,player) end)
    local function resetBoss()
        checkpoint,checkRoom,proof,cleared=nil,nil,nil,0
    end
    mod:AddCallback(ModCallbacks.MC_POST_NEW_ROOM,resetBoss)
    mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED,function(_,continued)
        local job=queue[index]
        if not job or continued then return abort("unexpected start") end
        if not pending then
            if queue.menuSlot1 then return abort("unexpected bootstrap") end
            event("bootstrap d6 "..tostring(Isaac.GetPersistentGameData():Unlocked(29)))
            if not Isaac.GetPersistentGameData():Unlocked(29) then return abort("invalid bootstrap") end
            restart=true
            return
        end
        local id,seed=Isaac.GetPlayer(0):GetPlayerType(),game:GetSeeds():GetStartSeed()
        event("begin "..job[1].." "..job[3].." "..job[2])
        profile()
        event(table.concat({"loadout",id,seed,Isaac.GetPlayer(0):GetActiveItem(0),game.Difficulty,
            tostring(Isaac.GetPersistentGameData():Unlocked(29))}," "))
        if queue.menuSlot1 and not matchesProfile() then return abort("profile after start") end
        if queue.requiredUnlocks then event("fixture dead-god "..#queue.requiredUnlocks) end
        routeIndex=job[2]==12 and 1 or job[2]
        active,pending,frames=true,false,0
        local difficulty=job[2]==12 and Difficulty.DIFFICULTY_GREEDIER or Difficulty.DIFFICULTY_HARD
        if id~=job[1] or seed~=job[3] or game.Difficulty~=difficulty
            or game:IsGreedMode()~=(job[2]==12) then return finish("mismatch") end
        resetBoss()
        lastRoom,stage,roomTime,clearSince,signature=nil,nil,0,nil,0
        priorRoom,shuttles,priorHp=nil,0,nil
        enabled,autoUse,combatOnly=not replay,true,false
        reset()
        if type(audit)=="function" and not audited[id] then
            audited[id]=true
            local ok,result=pcall(audit,Isaac.GetPlayer(0),job[2]==12 and "Greed" or Routes.names[routeIndex])
            if not ok then return abort("audit "..tostring(result)) end
            event(result)
        end
    end)
    if replay then
        -- Run before the mod's update. No recorded movement is injected.
        mod:AddPriorityCallback(ModCallbacks.MC_POST_UPDATE,CallbackPriority.EARLY,function()
            if not active or replay.started then return end
            local frame=game:GetFrameCount()
            if frame<replay.frame then return end
            if frame~=replay.frame or Isaac.GetPlayer(0):GetActiveItem(0)~=replay.item then
                return abort("reference start mismatch")
            end
            replay.started,enabled=true,true
            event("replay enable "..frame)
        end)
    end
    local function target()
        return game:IsGreedMode() and "Greed" or Routes.names[routeIndex]
    end
    local function record(route,source)
        if route~=target() or checkpoint then return end
        checkpoint,checkRoom,proof=route,game:GetLevel():GetCurrentRoomIndex(),source
        event("boss "..route.." "..checkRoom)
    end
    mod:AddCallback(ModCallbacks.MC_POST_NPC_DEATH,function(_,npc)
        if not active then return end
        local route=Routes.finalBoss(npc.Type,npc.Variant,game:GetLevel())
        if route then record(route,npc.Type.."."..npc.Variant) end
    end)
    -- Some endings bypass normal NPC teardown. Accept the game's completion
    -- event as independent evidence when available, never a saved unlock.
    if ModCallbacks.MC_POST_COMPLETION_EVENT and CompletionType then
        local C=CompletionType
        local completions={
            [C.ISAAC]="Isaac",[C.BLUE_BABY]="Chest",[C.SATAN]="Satan",[C.LAMB]="Dark",
            [C.MEGA_SATAN]="Mega",[C.HUSH]="Hush",[C.MOTHER]="Mother",[C.BEAST]="Beast",
            [C.DELIRIUM]="Void",[C.ULTRA_GREEDIER]="Greed"
        }
        mod:AddCallback(ModCallbacks.MC_POST_COMPLETION_EVENT,function(_,code)
            local route=completions[code]
            if active and route and Routes.finalRoom(route,game:GetLevel()) then record(route,"event."..code) end
        end)
    end
    local function sample(p,level)
        event(table.concat({"frame",frames,level:GetStage(),level:GetCurrentRoomIndex(),
            math.floor(p.Position.X),math.floor(p.Position.Y),p:GetHearts(),p:GetSoulHearts(),status}," "))
    end
    local function switches(room)
        local list={}
        for i=0,room:GetGridSize()-1 do
            local grid=room:GetGridEntity(i)
            if grid and grid:GetType()==GridEntityType.GRID_PRESSURE_PLATE then
                list[#list+1]=table.concat({i,grid:GetVariant(),grid.State,room:GetGridCollision(i)},":")
            end
        end
        if #list==0 then return end
        event("plates "..frames.." "..status.." "..table.concat(list," "))
        if frames-roomTime==300 and not fight.plateFocus then
            local layout={}
            for i=0,room:GetGridSize()-1 do
                local grid=room:GetGridEntity(i)
                local kind=grid and grid:GetType()
                local tile=kind==GridEntityType.GRID_PRESSURE_PLATE and "P"
                    or kind==GridEntityType.GRID_POOP and ("p"..grid:GetVariant())
                    or kind==GridEntityType.GRID_SPIKES and "S"
                    or kind==GridEntityType.GRID_SPIKES_ONOFF and "T"
                    or kind and room:GetGridCollision(i)==2 and ("["..kind.."]")
                    or (room:GetGridCollision(i)==0 and "." or tostring(room:GetGridCollision(i)))
                if i%room:GetGridWidth()==0 then layout[#layout+1]="/" end
                layout[#layout+1]=tile
            end
            event("layout "..table.concat(layout))
        end
    end
    local function won(ending)
        if not checkpoint or checkpoint~=target() then return false end
        local level,p=game:GetLevel(),Isaac.GetPlayer(0)
        if checkRoom~=level:GetCurrentRoomIndex() or not Routes.finalRoom(checkpoint,level)
            or not p or p:IsDead() then return false end
        if checkpoint=="Rush" and not Routes.rushComplete(game:GetRoom(),level) then return false end
        sample(p,level)
        event(table.concat({"final",checkpoint,checkRoom,level:GetStage(),frames,proof,ending}," "))
        finish("win")
        return true
    end
    mod:AddCallback(ModCallbacks.MC_POST_GAME_END,function(_,dead)
        -- Beast and Mega Satan can transition straight to an ending.
        if active and not dead and (checkpoint=="Mega" or checkpoint=="Beast") and won("ending") then return end
        finish(dead and "death" or "wrong-ending")
    end)
    mod:AddCallback(ModCallbacks.MC_POST_UPDATE,function()
        if not active then return end
        if replay and not replay.started then return end
        frames=frames+1
        if not enabled then return finish("disabled") end
        local p,level,room=Isaac.GetPlayer(0),game:GetLevel(),game:GetRoom()
        local id=level:GetCurrentRoomIndex()
        local hp=p:GetHearts()+p:GetSoulHearts()
        if not room:IsClear() or hp~=priorHp or stage~=level:GetStage() then
            priorRoom,shuttles=nil,0
        end
        priorHp=hp
        if lastRoom~=id or stage~=level:GetStage() then
            -- A room-local idle timer resets on every transition. Catch
            -- rapid A-B-A trips separately, allowing ordinary backtracking.
            shuttles=(priorRoom==id and frames-roomTime<=45) and shuttles+1 or 0
            if shuttles>=8 then
                event("loop "..stage.." "..lastRoom.." "..id.." "..frames)
                sample(p,level)
                return finish("stuck")
            end
            priorRoom=lastRoom
            lastRoom,stage,roomTime,clearSince=id,level:GetStage(),frames,nil
            visitedCells,visitedGoals={},{}
        end
        local mask=0
        for i=0,11 do if held[i] then mask=mask | (1<<i) end end
        signature=(signature*31+mask*997+math.floor(p.Position.X*10)*311+
            math.floor(p.Position.Y*10)*173+hp*89+id*11+stage) & 0x7fffffff
        if room:IsClear() then
            -- Permit long loot sweeps, but not an oscillation between
            -- the same cells or an endless sequence of repeated goals.
            local cell=room:GetGridIndex(p.Position)
            if not clearSince or not visitedCells[cell] or (goalKey and not visitedGoals[goalKey]) then
                clearSince=frames
                visitedCells[cell]=true
                if goalKey then visitedGoals[goalKey]=true end
            end
            if target()=="Rush" and Routes.rushComplete(room,level) then record("Rush","flag.33") end
            if checkpoint then
                cleared=cleared+1
                if cleared>=3 and won("clear") then return end
            end
        else clearSince,cleared=nil,0 end
        if clearSince and frames-clearSince>1050 then return finish("stuck") end
        local age=frames-roomTime
        if not room:IsClear() and (age==20 or age==300 or age==1050) then switches(room) end
        if replay and frames>=replay.length then return finish("reference-end") end
        if frames-roomTime>13500 or frames>135000 then return finish("timeout") end
        if frames%90==1 then
            if frames-roomTime>300 and (not room:IsClear() or status=="Combat") then
                local list={}
                for _,e in ipairs(Isaac.GetRoomEntities()) do
                    if e:IsActiveEnemy(false) and #list<8 then
                        list[#list+1]=string.format("%d.%d@%d,%d hp%.1f %s %s",e.Type,e.Variant,
                            math.floor(e.Position.X),math.floor(e.Position.Y),e.HitPoints,
                            tostring(e:IsVulnerableEnemy()),e:GetSprite():GetAnimation())
                    end
                end
                event("aim "..mask.." "..tostring(charging and charging.held).." "..table.concat(list," / "))
            end
            event("digest "..frames.." "..signature)
            sample(p,level)
        end
    end)
    local advancing=false
    local transition=false
    mod:AddCallback(ModCallbacks.MC_POST_NEW_LEVEL,function() transition=true end)
    mod:AddCallback(ModCallbacks.MC_POST_RENDER,function()
        if restart and not advancing then restart=false return start() end
        if advancing or not active or frames<5 then return end
        if transition then transition=false return end
        advancing=true
        for i=1,queue.updates or 32 do
            -- Let the engine run item animations and changes of room
            -- outside nested render callbacks.
            if not active or request or transition or game:IsPaused() then break end
            local room=game:GetLevel():GetCurrentRoomIndex()
            game:Update()
            if not active or game:GetLevel():GetCurrentRoomIndex()~=room then break end
        end
        advancing=false
    end)
end
