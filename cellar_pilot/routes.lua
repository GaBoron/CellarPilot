-- Plan against actual doors and exits. Never turn an unavailable branch
-- into an automatic choice of the opposite ending.
local Routes = {}
local R,G,C,S = RoomType,GridRooms,CollectibleType,LevelStage
Routes.names={"Auto","Chest","Dark","Mega","Rush","Hush","Void","Mother","Beast","Isaac","Satan"}

local special = {
    [G.ROOM_BOSSRUSH_IDX]="Rush", [G.ROOM_MEGA_SATAN_IDX]="Mega",
    [G.ROOM_BLUE_WOOM_IDX]="Hush", [G.ROOM_THE_VOID_IDX]="Void",
    [G.ROOM_SECRET_EXIT_IDX]="Alt",
    [G.ROOM_MINESHAFT_IDX]="Mines"
}

function Routes.current(level)
    local raw=level:GetCurrentRoomIndex()
    return raw<0 and raw or level:GetCurrentRoomDesc().SafeGridIndex
end

-- Clear the path between both rooms before giving up normal health. A
-- ghost can then return to the mirror without fighting another room first.
local function planMirror(s,room)
    local floor=s.progress.floor
    if not floor then return end
    for slot=0,7 do
        local door=room:GetDoor(slot)
        if door and door.TargetRoomIndex==G.ROOM_MIRROR_IDX then
            s.hasMirrorDoor=true
            floor.mirrorIndex=s.index
            break
        end
    end
    if floor.mirrorIndex==s.index and not s.hasMirrorDoor then floor.mirrorIndex=nil end
    local quest=s.route=="Mother" or s.route=="Auto"
    if s.mirror then
        if s.fragment1 or not quest then
            s.crossMirror=true
            s.mirrorRoom=floor.mirrorIndex
        end
        return
    end
    if not quest or s.fragment1 or not s.autoUse then return end
    s.findMirror=true
    -- The soul carries Tainted Forgotten through the glass directly.
    local id=s.role.id
    s.crossMirror=s.lost or id==PlayerType.PLAYER_THEFORGOTTEN_B or id==PlayerType.PLAYER_THESOUL_B
    if s.crossMirror then
        s.mirrorRoom=floor.mirrorIndex
    elseif floor.mirrorIndex then
        s.fireRoom=floor.whiteFireIndex
    end
end

function Routes.touchWhiteFire(s)
    if not s.findMirror or s.crossMirror then return false end
    local floor=s.progress.floor
    floor.whiteFireIndex=s.index
    return floor.mirrorIndex~=nil
end

function Routes.plan(state,level,room,route,progress)
    local player=state.player
    state.route,state.stage,state.room=route,level:GetStage(),room:GetType()
    state.index=Routes.current(level)
    state.progress=progress
    state.greed=Game():IsGreedMode()
    if state.greed then
        state.route,route="Greed","Greed"
        state.wave=level.GreedModeWave
        state.waveLimit=Game().Difficulty==Difficulty.DIFFICULTY_GREEDIER and 11 or 10
    end
    state.mirror=room:IsMirrorWorld()
    state.ascent=Game():GetStateFlag(GameStateFlag.STATE_BACKWARDS_PATH)
    state.photo=player:HasCollectible(C.COLLECTIBLE_NEGATIVE) or player:HasCollectible(C.COLLECTIBLE_POLAROID)
    state.needFool=route=="Beast" and state.stage==S.STAGE3_2 and not state.ascent
        and player:GetCard(0)==0 and player:GetPill(0)==0
    state.alt=level:GetStageType()>=StageType.STAGETYPE_REPENTANCE
    -- GetStage uses chapter-local numbering on the alternate path, too.
    -- An XL chapter may report its first floor while exposing both bosses.
    local xl=(level:GetCurses() & LevelCurse.CURSE_OF_LABYRINTH)~=0
    local last=state.stage+(xl and state.stage%2==1 and 1 or 0)
    if route=="Mother" then
        if not state.alt and last<=S.STAGE1_2 then state.gate="water"
        elseif (state.alt and last==S.STAGE1_2) or (not state.alt and last<=S.STAGE2_2) then
            state.gate="mines"
        elseif (state.alt and last==S.STAGE2_2) or (not state.alt and last==S.STAGE3_1) then
            state.gate="mausoleum"
        elseif state.alt and last==S.STAGE3_2 then state.gate="flesh" end
        state.lastGate=last%2==0 or state.gate=="mausoleum"
    end
    state.cathedral=state.stage==S.STAGE5 and level:GetStageType()==StageType.STAGETYPE_WOTL
    state.dark=route=="Dark" or route=="Satan" or (route~="Chest" and route~="Isaac"
        and player:HasCollectible(C.COLLECTIBLE_NEGATIVE)
        and not player:HasCollectible(C.COLLECTIBLE_POLAROID))
    state.fragment1=player:HasCollectible(C.COLLECTIBLE_KNIFE_PIECE_1)
    state.fragment2=player:HasCollectible(C.COLLECTIBLE_KNIFE_PIECE_2)
    if state.mirror or (state.alt and last==S.STAGE1_2 and not state.greed and not state.ascent) then
        planMirror(state,room)
    end
    state.keyComplete=player:HasCollectible(C.COLLECTIBLE_KEY_PIECE_1)
        and player:HasCollectible(C.COLLECTIBLE_KEY_PIECE_2)
    state.reserveBombs=route=="Mother" and 2 or (route=="Mega" and not state.keyComplete and 1 or 0)
    if route=="Beast" and state.stage<=S.STAGE3_2 and player:GetCard(0)~=Card.CARD_FOOL then
        state.reserveBombs=1
    end
    local seconds=Game().TimeCounter/30
    local deadline
    if route=="Rush" and state.stage<=S.STAGE3_2 then deadline=state.alt and 1500 or 1200 end
    if (route=="Hush" or route=="Void") and state.stage<=S.STAGE4_2 then deadline=1800 end
    local remaining=route=="Rush" and S.STAGE3_2 or S.STAGE4_2
    state.racing=deadline and seconds<deadline and deadline-seconds<120+(remaining-state.stage)*160
    state.late=deadline and seconds>=deadline
end

function Routes.special(id,kind)
    if id==G.ROOM_MIRROR_IDX then return "Mirror" end
    if kind==R.ROOM_BOSSRUSH then return "Rush" end
    if kind==R.ROOM_SECRET_EXIT then return "Alt" end
    return special[id]
end

function Routes.branch(door,state)
    local branch,route=door.branch,state.route
    if branch=="Mirror" and state.crossMirror then return -10 end
    if branch==route or (branch=="Hush" and route=="Void") then return -10 end
    if route=="Auto" and branch=="Alt" and state.stage==S.STAGE1_2 and not state.alt
        and state.autoUse and not state.role.fragile and state.role.hp>=7
        and state.player.Damage>=4 and (not door.locked or state.freeDoor or state.keys>=2) then
        return -7
    end
    if route=="Beast" and branch=="Alt" and state.stage==S.STAGE3_2 and state.photo then return -9 end
    if route=="Mother" then
        if branch=="Alt" and (state.gate=="water" or (state.gate=="mines" and state.fragment1)
            or (state.gate=="mausoleum" and state.fragment2)
            or (state.gate=="flesh" and not state.progress.floor.heart)) then return -8 end
        if branch=="Mines" and state.fragment1 and not state.fragment2 then return -8 end
    end
end

function Routes.item(id,state)
    if state.mirror and id==C.COLLECTIBLE_KNIFE_PIECE_1 then return -3,"Knife piece" end
    if id==C.COLLECTIBLE_POLAROID or id==C.COLLECTIBLE_NEGATIVE then
        if state.route=="Isaac" or state.route=="Satan" then return nil,"Skip photo" end
        local preferred=state.dark and C.COLLECTIBLE_NEGATIVE or C.COLLECTIBLE_POLAROID
        return id==preferred and -4 or 15,"Photo"
    end
    if id==C.COLLECTIBLE_KEY_PIECE_1 or id==C.COLLECTIBLE_KEY_PIECE_2 then return -3,"Key piece" end
    if state.route=="Mother" and (id==C.COLLECTIBLE_KNIFE_PIECE_1 or id==C.COLLECTIBLE_KNIFE_PIECE_2) then
        return -3,"Knife piece"
    end
    if state.route=="Beast" and id==C.COLLECTIBLE_DADS_NOTE then return -3,"Ascent" end
end

function Routes.exit(kind,state)
    local route,stage=state.route,state.stage
    if state.mirror then return false end
    if kind=="Void" then return route=="Void" end
    if kind=="Light" then
        if state.ascent then return true end
        if stage==S.STAGE4_2 and route=="Hush" then return false end
        return not state.dark and route~="Mother" and route~="Beast"
    end
    if kind=="Chest" then
        -- The same big chest can end a run or lead to the next floor.
        -- Check the actual floor and held photo even on a resumed run.
        if stage==S.STAGE5 and state.room==R.ROOM_BOSS and
            (route=="Chest" or route=="Dark" or route=="Mega" or route=="Void") then
            if state.cathedral then
                return route~="Dark" and state.player:HasCollectible(C.COLLECTIBLE_POLAROID)
            end
            return route~="Chest" and state.player:HasCollectible(C.COLLECTIBLE_NEGATIVE)
        end
        if route=="Void" or route=="Mother" or route=="Beast" or route=="Mega"
            or route=="Isaac" or route=="Satan" or route=="Greed"
            or route=="Chest" or route=="Dark" then return state.progress.defeated==route end
        if route=="Rush" then return state.progress.rush end
        if route=="Hush" then return state.progress.defeated=="Hush" end
        return true
    end
    if route=="Mother" and state.gate=="flesh" and not state.progress.floor.heart then return false end
    if state.room==R.ROOM_SECRET_EXIT or state.index==G.ROOM_BLUE_WOOM_IDX
        or (state.greed and state.room==R.ROOM_GREED_EXIT) then return true end
    if state.room~=R.ROOM_BOSS and state.room~=R.ROOM_DEVIL then return false end
    if route=="Mother" then
        if state.gate=="mines" and not state.fragment1 then return false end
        if state.lastGate and state.gate~="flesh" and (not state.alt or state.gate=="mausoleum") then
            return false
        end
    end
    if route=="Beast" and stage==S.STAGE3_2 then return false end
    if route=="Rush" and stage==S.STAGE3_2 and not state.progress.rush then return false end
    if stage==S.STAGE4_2 or stage==S.STAGE4_3 then
        if route=="Mother" then return state.alt end
        if route=="Hush" and stage==S.STAGE4_2 then return false end
        return state.dark or route=="Auto" or route=="Void"
    end
    return true
end

-- Only final forms count. Hands, projectiles, horsemen and earlier phases
-- can share their parent's entity type. Delirium can mimic earlier bosses.
local E=EntityType
local finals={
    [E.ENTITY_ISAAC]={[0]="Isaac",[1]="Chest"},
    [E.ENTITY_SATAN]={[10]="Satan"}, [E.ENTITY_THE_LAMB]={[0]="Dark"},
    [E.ENTITY_MEGA_SATAN_2]={[0]="Mega"}, [E.ENTITY_HUSH]={[0]="Hush"},
    [E.ENTITY_MOTHER]={[10]="Mother"}, [E.ENTITY_BEAST]={[0]="Beast"},
    [E.ENTITY_DELIRIUM]={[0]="Void"}
}
local stages={
    Isaac=S.STAGE5,Satan=S.STAGE5,Chest=S.STAGE6,Dark=S.STAGE6,Mega=S.STAGE6,
    Hush=S.STAGE4_3,Beast=S.STAGE8,Void=S.STAGE7,Greed=S.STAGE7_GREED
}
function Routes.finalRoom(route,level)
    if not route or Game():IsGreedMode()~=(route=="Greed") then return false end
    local id,stage=level:GetCurrentRoomIndex(),level:GetStage()
    if route=="Rush" then
        return id==G.ROOM_BOSSRUSH_IDX and (stage==S.STAGE3_1 or stage==S.STAGE3_2)
    end
    if id==G.ROOM_BOSSRUSH_IDX or (id==G.ROOM_MEGA_SATAN_IDX)~=(route=="Mega") then return false end
    if route=="Mother" then
        return (stage==S.STAGE4_1 or stage==S.STAGE4_2)
            and level:GetStageType()>=StageType.STAGETYPE_REPENTANCE
    end
    return stage==stages[route]
end

function Routes.finalBoss(kind,variant,level)
    local route=finals[kind] and finals[kind][variant]
    if kind==E.ENTITY_ULTRA_GREED then
        local final=Game().Difficulty==Difficulty.DIFFICULTY_GREEDIER and 1 or 0
        if variant==final then route="Greed" end
    end
    if route and Routes.finalRoom(route,level) then return route end
end

function Routes.rushComplete(room,level)
    return room:GetType()==R.ROOM_BOSSRUSH and Routes.finalRoom("Rush",level)
        and Game():GetStateFlag(GameStateFlag.STATE_BOSSRUSH_DONE) and room:IsClear()
end

function Routes.observe(progress,room,level,enemies)
    local floor=progress.floor
    if Routes.rushComplete(room,level) then progress.rush=true end
    if level:GetCurrentRoomIndex()==G.ROOM_SECRET_EXIT_IDX then
        for _,e in ipairs(enemies) do
            if e.kind==E.ENTITY_MOMS_HEART then floor.sawHeart=true end
        end
        if floor.sawHeart and room:IsClear() and #enemies==0 then floor.heart=true end
    end
    if not floor.boss and #enemies==0 then return end
    local id=Routes.current(level)
    if floor.where~=id then floor.boss=nil end
    if not room:IsClear() then
        for _,e in ipairs(enemies) do
            local target=Routes.finalBoss(e.kind,e.variant,level)
            if target then floor.boss,floor.where=target,id end
        end
    elseif floor.boss and #enemies==0 and Routes.finalRoom(floor.boss,level) then
        progress.defeated=floor.boss
        floor.boss=nil
    end
end

function Routes.blocked(state)
    if state.progress.defeated==state.route then return "Target cleared" end
    if state.route=="Rush" and state.progress.rush then return "Rush cleared" end
    if state.route=="Beast" then return "Need ascent" end
    if state.route=="Mother" then return "Check knife / alt door" end
    if state.late then return "Timed gate missed" end
    if state.route~="Auto" then return "Check "..state.route.." path" end
    return "Manual travel"
end

return Routes
