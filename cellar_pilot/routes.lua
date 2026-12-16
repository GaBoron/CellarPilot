-- Plan against actual doors and exits. Never turn an unavailable branch
-- into an automatic choice of the opposite ending.
local Routes = {}
local R,G,C,S = RoomType,GridRooms,CollectibleType,LevelStage
Routes.names={"Auto","Chest","Dark","Mega","Rush","Hush","Void","Mother","Beast","Isaac","Satan"}

local special = {
    [G.ROOM_BOSSRUSH_IDX]="Rush", [G.ROOM_MEGA_SATAN_IDX]="Mega",
    [G.ROOM_BLUE_WOOM_IDX]="Hush", [G.ROOM_THE_VOID_IDX]="Void",
    [G.ROOM_SECRET_EXIT_IDX]="Alt", [G.ROOM_MIRROR_IDX]="Mirror",
    [G.ROOM_MINESHAFT_IDX]="Mines"
}

function Routes.current(level)
    local raw=level:GetCurrentRoomIndex()
    return raw<0 and raw or level:GetCurrentRoomDesc().SafeGridIndex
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
    state.dark=route=="Dark" or route=="Satan" or (route~="Chest" and route~="Isaac"
        and player:HasCollectible(C.COLLECTIBLE_NEGATIVE)
        and not player:HasCollectible(C.COLLECTIBLE_POLAROID))
    state.fragment1=player:HasCollectible(C.COLLECTIBLE_KNIFE_PIECE_1)
    state.fragment2=player:HasCollectible(C.COLLECTIBLE_KNIFE_PIECE_2)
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
    if kind==R.ROOM_BOSSRUSH then return "Rush" end
    if kind==R.ROOM_SECRET_EXIT then return "Alt" end
    return special[id]
end

function Routes.branch(door,state)
    local branch,route=door.branch,state.route
    if branch==route or (branch=="Hush" and route=="Void") then return -10 end
    if route=="Auto" and branch=="Alt" and state.stage==S.STAGE1_2 and not state.alt
        and state.autoUse and not state.role.fragile and state.role.hp>=7
        and state.player.Damage>=4 and (not door.locked or state.freeDoor or state.keys>=2) then
        return -7
    end
    if route=="Beast" and branch=="Alt" and state.stage==S.STAGE3_2 and state.photo then return -9 end
    if route=="Mother" then
        if branch=="Alt" and (state.stage<=2 or (state.stage<=4 and state.fragment1)
            or (state.stage>=5 and state.fragment2)) then return -8 end
        if branch=="Mirror" and ((state.mirror and state.fragment1)
            or (not state.mirror and not state.fragment1 and state.lost)) then return -8 end
        if branch=="Mines" and state.fragment1 and not state.fragment2 then return -8 end
    end
end

function Routes.item(id,state)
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
        if route=="Void" or route=="Mother" or route=="Beast" or route=="Mega"
            or route=="Isaac" or route=="Satan" or route=="Greed"
            or route=="Chest" or route=="Dark" then return state.progress.defeated==route end
        if route=="Rush" then return state.progress.rush end
        if route=="Hush" then return state.progress.defeated=="Hush" end
        return true
    end
    if state.room==R.ROOM_SECRET_EXIT or state.index==G.ROOM_BLUE_WOOM_IDX
        or (state.greed and state.room==R.ROOM_GREED_EXIT) then return true end
    if state.room~=R.ROOM_BOSS and state.room~=R.ROOM_DEVIL then return false end
    if route=="Mother" then
        if not state.alt and (stage==2 or stage==4 or stage>=6) then return false end
        if state.alt and stage==S.STAGE2_1 and not state.fragment1 then return false end
        if state.alt and stage==S.STAGE3_1 and not state.fragment2 then return false end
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

-- Distinguish the requested boss from other bosses on the same floor.
local bosses={
    [EntityType.ENTITY_SATAN]="Satan",[EntityType.ENTITY_ULTRA_GREED]="Greed",
    [EntityType.ENTITY_MEGA_SATAN_2]="Mega",[EntityType.ENTITY_THE_LAMB]="Dark",
    [EntityType.ENTITY_HUSH]="Hush",[EntityType.ENTITY_MOTHER]="Mother",
    [EntityType.ENTITY_BEAST]="Beast",[EntityType.ENTITY_DELIRIUM]="Void"
}
function Routes.observe(progress,room,level,enemies)
    local floor=progress.floor
    if room:GetType()==R.ROOM_BOSSRUSH then
        if not room:IsClear() and #enemies>0 then floor.startedRush=true end
        if floor.startedRush and room:IsClear() then progress.rush=true end
    end
    if not room:IsClear() then
        for _,e in ipairs(enemies) do
            local target=bosses[e.kind]
            if e.kind==EntityType.ENTITY_ISAAC and e.variant==0 then target="Isaac" end
            if e.kind==EntityType.ENTITY_ISAAC and e.variant==1 then target="Chest" end
            if target then floor.boss,floor.where=target,Routes.current(level) end
        end
    elseif floor.boss and floor.where==Routes.current(level) then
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
