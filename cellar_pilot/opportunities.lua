-- Map information is read-only. All payments, doors and grid interactions
-- happen through walking or a single normal input, with a way out planned first.
local Nav=include("navigation")
local Gates=include("gates")
local Sacrifice=include("sacrifice")
local O={}
local C,R,G=CollectibleType,RoomType,GridEntityType
local directions={{-1,0},{0,-1},{1,0},{0,1}}

function O.floor(continued)
    return {tried={},sacrifices={},unknown=continued}
end

local function candidate(state,goals,x,y,label,key,rank,action)
    key=state.index.."/"..key
    if state.progress.floor.tried[key] then return false end
    goals[#goals+1]={x=x,y=y,label=label,key=key,rank=rank,action=action,
        collect=true,protect=action.resource~=nil}
    return true
end

-- Interact only if there is a surplus after reserving a door, a shop
-- purchase and the resources needed by the selected branch.
local function payment(s,v)
    if not s or not s.autoUse or s.racing or s.role.twins then return end
    if v==4 and s.coins>15 then return "Beggar","coins" end
    if v==7 and s.keys>2 then return "Key master","keys" end
    if v==9 and s.bombs>s.reserveBombs+2 then return "Bomb bum","bombs" end
    if v==13 and s.coins>=20 and s.player:GetActiveItem(0)>0
        and s.player:NeedsCharge(0) then return "Battery bum","coins" end
    local role=s.role
    local cost=s.stage>=LevelStage.STAGE4_1 and 2 or 1
    if not role.canDonate or role.red-cost<4 then return end
    if v==2 and (s.coins<15 or role.bloodBonus) then return "Donate","hp" end
    if v==5 and (role.bloodBonus or role.red-cost>=6) then return "Devil beggar","hp" end
end

function O.machine(s,map,goals,e)
    local x,y=e.Position.X,e.Position.Y
    local label,resource=payment(s,e.Variant)
    if s and s.autoUse and e.Variant==8 and s.room==R.ROOM_SHOP and not s.racing and not s.greed
        and s.progress.bank=="Save" and s.coins>=30 and not s.role.twins then
        label,resource="Donate coin","coins"
    end
    if s and s.lowGate then
        label,resource=nil,nil
        if s.payAt==e.InitSeed then label,resource="Pay for challenge","hp" end
    end
    if s and s.normalGate and resource=="hp" then label=nil end
    if label and candidate(s,goals,x,y,label,"slot"..e.InitSeed,65,{resource=resource}) then return end
    map.cells[Nav.index(map,x,y)]=nil
end

local function bomb(s,reserve)
    if s.hasMirrorDoor or s.role.twins or s.role.critical or s.role.id==PlayerType.PLAYER_BLUEBABY_B
        or (s.bombs<=reserve and not s.player:HasGoldenBomb()) then return end
    for _,id in ipairs({C.COLLECTIBLE_BOMBER_BOY,C.COLLECTIBLE_SCATTER_BOMBS,
        C.COLLECTIBLE_MR_MEGA,C.COLLECTIBLE_ROCKET_IN_A_JAR,C.COLLECTIBLE_FAST_BOMBS}) do
        if s.player:HasCollectible(id) then return end
    end
    return {source="Bomb",id=1,action=ButtonAction.ACTION_BOMB}
end

O.bomb=bomb
O.candidate=candidate

local function active(s,id)
    if s.player:GetActiveItem(0)==id and not s.player:NeedsCharge(0) then
        return {source="Item",id=id,action=ButtonAction.ACTION_ITEM}
    end
end

local function card(s,id)
    if s.player:GetCard(0)==id and not s.player:HasCollectible(C.COLLECTIBLE_ECHO_CHAMBER) then
        return {source="Card",id=id,action=ButtonAction.ACTION_PILLCARD}
    end
end

local function bridge(level,i)
    local found=false
    for slot=0,3 do
        local _,kind,desc=Gates.neighbor(level,i,slot)
        if kind==R.ROOM_ULTRASECRET and (desc.VisitedCount or 0)==0 then found=true end
        if kind==R.ROOM_BOSS or kind==R.ROOM_CURSE or kind==R.ROOM_SECRET
            or kind==R.ROOM_SUPERSECRET then return false end
    end
    return found
end

local function walls(s,room,level,goals)
    if s.index<0 or s.index>=169 or s.racing or s.lowGate or s.mirror or s.room==R.ROOM_BOSS
        or s.room==R.ROOM_CURSE or s.room==R.ROOM_CHALLENGE then return end
    local shape=room:GetRoomShape()
    local wide=shape==6 or shape==7 or shape>=8
    local tall=shape==4 or shape==5 or shape>=8
    local red=active(s,C.COLLECTIBLE_RED_KEY)
        or (s.route~="Beast" and card(s,Card.CARD_CRACKED_KEY))
    local spend=bomb(s,s.reserveBombs)
    if not spend and not red then return end
    for slot=0,7 do
        local side=slot%4
        local d=directions[side+1]
        local door=room:GetDoor(slot)
        local source=s.index
        if (side==2 and wide) or (slot>=4 and side%2==1) then source=source+1 end
        if (side==3 and tall) or (slot>=4 and side%2==0) then source=source+13 end
        local n,kind,desc=Gates.neighbor(level,source,side)
        if door and door.TargetRoomIndex>=0 then
            n=door.TargetRoomIndex
            desc=level:GetRoomByIdx(n)
            kind=desc.Data and desc.Data.Type or door.TargetRoomType
        end
        if n and (not desc or (desc.VisitedCount or 0)==0) and not (door and door:IsOpen())
            and (door or room:IsDoorSlotAllowed(slot)) then
            local pos=room:GetDoorSlotPosition(slot)
            local x,y=pos.X-40*d[1],pos.Y-40*d[2]
            local super=kind==R.ROOM_SUPERSECRET
            if spend and (super or kind==R.ROOM_SECRET or Gates.side(s,kind)) then
                local label=super and "Super secret" or kind==R.ROOM_SECRET and "Secret" or "Side passage"
                candidate(s,goals,x,y,label,"wall"..slot,super and 44 or 50,spend)
            elseif red and not door and not kind and bridge(level,n) then
                candidate(s,goals,x,y,"Red key","wall"..slot,55,red)
            end
        end
    end
end

function O.grid(s,map,goals,i,pos,kind,variant,gridState,varData)
    if not s or not s.autoUse then return end
    if kind==G.GRID_SPIKES and s.room==R.ROOM_SACRIFICE then
        map.cells[i]=nil
        Sacrifice.observe(s,i,pos,varData)
        return
    end
    local statue=kind==G.GRID_STATUE and s.room==R.ROOM_ANGEL and s.route=="Mega"
        and not s.keyComplete and s.role.hp>=5
    local skull=kind==G.GRID_ROCK_ALT2 and s.needFool
    if statue or skull then
        local use=bomb(s,0)
        if use then
            for _,d in ipairs(directions) do
                candidate(s,goals,pos.X+d[1]*40,pos.Y+d[2]*40,
                    statue and "Angel statue" or "Marked skull","rock"..i,54,use)
            end
        end
    elseif kind==G.GRID_PRESSURE_PLATE and variant==3 and gridState==0
        and s.alt and s.gate=="mausoleum" and s.fragment1 and not s.fragment2 then
        candidate(s,goals,pos.X,pos.Y,"Rail switch","rail"..i,5,{touch=true})
    elseif kind==G.GRID_PRESSURE_PLATE and variant==2 and s.greed and s.wave<s.waveLimit then
        candidate(s,goals,pos.X,pos.Y,"Next wave","wave"..s.wave,75,{touch=true})
    end
end

function O.room(s,room,level,goals,map)
    if not s or not s.autoUse then return end
    local spike=s.spike
    if spike and not map.nearBomb and not map.pursued and #map.blasts==0
        and s.player:GetDamageCooldown()==0 and not s.player:HasInvincibility() then
        local target=Sacrifice.target(s,s.index,Sacrifice.spareHearts(s,map,Nav))
        if target and candidate(s,goals,spike.x,spike.y,
            "Sacrifice "..(spike.paid+1).."/"..target,"spike"..spike.paid,66,
            {resource="hp",sacrifice=spike}) then
            map.cells[spike.index]={x=spike.x,y=spike.y}
        end
    end
    walls(s,room,level,goals)
    if s.route=="Beast" and s.stage==LevelStage.STAGE3_2 and s.room==R.ROOM_BOSS
        and not s.alt and s.photo then
        local use=card(s,Card.CARD_FOOL)
        local pos=s.player.Position
        if use then candidate(s,goals,pos.X,pos.Y,"Return","fool",80,use) end
    end
    for slot=0,7 do
        local door=room:GetDoor(slot)
        if door and not door:IsOpen() then
            local pos=door.Position
            local d=directions[slot%4+1]
            local x,y=pos.X-d[1]*40,pos.Y-d[2]*40
            if s.route=="Mega" and door.TargetRoomIndex==GridRooms.ROOM_MEGA_SATAN_IDX then
                local key=active(s,C.COLLECTIBLE_DADS_KEY)
                if key then candidate(s,goals,x,y,"Mega key","mega",4,key) end
            elseif s.gate=="flesh" and door.TargetRoomIndex==GridRooms.ROOM_SECRET_EXIT_IDX
                and s.room==R.ROOM_BOSS and not s.progress.floor.heart and s.fragment1 and s.fragment2 then
                local i=Nav.index(map,x-d[1]*80,y-d[2]*80)
                local cell=map.cells[i]
                if cell then
                    goals[#goals+1]={x=cell.x,y=cell.y,sx=d[1],sy=d[2],label="Flesh door",
                        key="flesh"..slot,rank=4,collect=true}
                end
            elseif s.gate=="mines" and door.TargetRoomIndex==GridRooms.ROOM_SECRET_EXIT_IDX
                and s.fragment1 then
                local key="mines"..slot
                local first=s.progress.floor.tried[s.index.."/"..key]
                local use=bomb(s,first and 0 or 1)
                if use then candidate(s,goals,x,y,"Mines door",first and key.."b" or key,52,use) end
            end
        end
    end
end

local function retreat(map,goals,goal,p,range,origin)
    local blocked={}
    for _,other in ipairs(goals) do
        if other~=goal and (other.protect or not other.collect) then
            local i=Nav.index(map,other.x,other.y)
            if map.cells[i] then blocked[i],map.cells[i]=map.cells[i],nil end
        end
    end
    local seen=Nav.reachable(map,p)
    for i,c in pairs(blocked) do map.cells[i]=c end
    local x,y=goal.x,goal.y
    if origin then x,y=origin.x,origin.y end
    local best,cost=nil,math.huge
    for _,node in pairs(seen) do
        local c=node.cell
        local distance=(c.x-x)^2+(c.y-y)^2
        local score=node.steps
        if origin then
            -- A turn with momentum costs more than a straight sprint.
            local dx,dy=c.x-p.x,c.y-p.y
            local length=math.max(1,math.sqrt(dx*dx+dy*dy))
            score=score+math.min(math.abs(dx),math.abs(dy))/80-(p.vx*dx+p.vy*dy)/length/8
        end
        if distance>=range^2 and score<cost then
            best,cost=c,score
        end
    end
    if best and (not origin or origin.live or (p.speed*34>=115 and cost<=p.speed+0.5)) then
        return {key="Retreat",label="Retreat",x=best.x,y=best.y,collect=true}
    end
end

-- Steer along the checked escape route instead of letting the short-range
-- repulsion of the planted bomb push us into a dead end. Keep tracking the
-- entity in case it rolls or is pushed toward the planned destination.
local function escapeBomb(map,goals,p,fight,frame)
    local plan=fight.planted
    local bomb
    for _,b in ipairs(map.bombs) do
        if b.id==plan.id or (not plan.id and (b.x-plan.x)^2+(b.y-plan.y)^2<48^2) then
            bomb=b
            break
        end
    end
    if not bomb then
        if plan.id then fight.planted=nil end
        return
    end
    plan.id=bomb.id
    local away=fight.retreat
    local distance=(p.x-bomb.x)^2+(p.y-bomb.y)^2
    if distance>plan.best+36 then plan.best,plan.since=distance,frame end
    if not map.cells[Nav.index(map,away.x,away.y)] or (away.x-bomb.x)^2+(away.y-bomb.y)^2<125^2
        or (distance<115^2 and frame-plan.since>=5) then
        local updated=retreat(map,goals,away,p,135,{x=bomb.x,y=bomb.y,live=true})
        if not updated then return end
        fight.retreat,plan.since=updated,frame
    end
    bomb.evacuating=true
    fight.untilFrame=math.max(fight.untilFrame,frame+2)
end

local function balance(s,key)
    if key=="hp" then return s.role.hp end
    return s[key]
end

-- On approach remember the pre-contact balance. If payment fails, step
-- off anyway. Only a confirmed loss advances the sacrifice counter.
function O.act(s,p,goal,map,goals,fight,frame)
    local floor=s.progress.floor
    local pending=fight.payment
    if pending then
        local paid=balance(s,pending.resource)<pending.before
        if paid or frame>=pending.stop or not goal or goal.key~=pending.key then
            if paid and pending.sacrifice then Sacrifice.confirm(s,p,pending.sacrifice) end
            if paid and pending.gate then floor.paidGate,floor.gateUntil=pending.gate,frame+50 end
            floor.tried[pending.key]=true
            fight.payment=nil
            local bombs=pending.sacrifice and pending.sacrifice.paid==7
            local delay=bombs and 60 or 35
            if pending.sacrifice then delay=math.max(delay,math.min(p.immune,90)) end
            fight.retreat,fight.untilFrame=pending.retreat,frame+delay
        end
    end
    if fight.planted then escapeBomb(map,goals,p,fight,frame) end
    if fight.retreat and frame<fight.untilFrame then return fight.retreat end
    fight.planted=nil
    local a=goal and goal.action
    if not a then return goal end
    local distance=(p.x-goal.x)^2+(p.y-goal.y)^2
    if a.resource then
        if distance<=52^2 and not fight.payment then
            local bombs=a.sacrifice and a.sacrifice.paid==7
            local away=retreat(map,goals,goal,p,bombs and 145 or 85)
            if not away then floor.tried[goal.key]=true return end
            fight.payment={resource=a.resource,before=balance(s,a.resource),key=goal.key,
                sacrifice=a.sacrifice,gate=s.lowGate,stop=frame+24,retreat=away}
        end
    elseif distance<=14^2 then
        if a.touch then floor.tried[goal.key]=true return goal end
        if a.source=="Bomb" then
            if map.nearBomb then return nil,nil,true end
            if p.vx^2+p.vy^2>1 then return goal end
            local away=retreat(map,goals,goal,p,145,p)
            if not away then return nil,nil,true end
            for _,e in ipairs(map.bystanders) do
                local pos=e.Position
                if e.InitSeed~=a.bank and (p.x-pos.X)^2+(p.y-pos.Y)^2<105^2 then return nil,nil,true end
            end
            fight.retreat,fight.untilFrame=away,frame+55
            fight.planted={x=p.x,y=p.y,best=0,since=frame}
        end
        floor.tried[goal.key]=true
        if a.keeper then floor.keeper=true end
        a.kind=goal.label
        fight.nextUse=frame+8
        return goal,a
    end
    return goal
end

return O
