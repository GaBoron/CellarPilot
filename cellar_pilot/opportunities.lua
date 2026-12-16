-- Map information is read-only. All payments, doors and grid interactions
-- happen through walking or a single normal input, with a way out planned first.
local Nav=include("navigation")
local O={}
local C,R,G=CollectibleType,RoomType,GridEntityType
local directions={{-1,0},{0,-1},{1,0},{0,1}}

function O.floor(continued)
    return {tried={},sacrifices=0,unknown=continued}
end

local function candidate(state,goals,x,y,label,key,rank,action)
    key=state.index.."/"..key
    if state.progress.floor.tried[key] then return false end
    goals[#goals+1]={x=x,y=y,label=label,key=key,rank=rank,action=action,
        collect=true,protect=true}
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
    if label and candidate(s,goals,x,y,label,"slot"..e.InitSeed,65,{resource=resource}) then return end
    map.cells[Nav.index(map,x,y)]=nil
end

local function bomb(s,reserve)
    if s.role.twins or s.role.critical or s.role.id==PlayerType.PLAYER_BLUEBABY_B
        or (s.bombs<=reserve and not s.player:HasGoldenBomb()) then return end
    for _,id in ipairs({C.COLLECTIBLE_BOMBER_BOY,C.COLLECTIBLE_SCATTER_BOMBS,
        C.COLLECTIBLE_MR_MEGA,C.COLLECTIBLE_ROCKET_IN_A_JAR,C.COLLECTIBLE_FAST_BOMBS}) do
        if s.player:HasCollectible(id) then return end
    end
    return {source="Bomb",id=1,action=ButtonAction.ACTION_BOMB}
end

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

local function adjacent(i,d)
    local x,y=i%13+d[1],math.floor(i/13)+d[2]
    if x>=0 and x<13 and y>=0 and y<13 then return y*13+x end
end

local function neighbor(level,i,d)
    local n=adjacent(i,d)
    if not n then return end
    local desc=level:GetRoomByIdx(n)
    return n,desc and desc.Data and desc.Data.Type,desc and desc.VisitedCount or 0
end

local function bridge(level,i)
    local found=false
    for _,d in ipairs(directions) do
        local _,kind,visits=neighbor(level,i,d)
        if kind==R.ROOM_ULTRASECRET and visits==0 then found=true end
        if kind==R.ROOM_BOSS or kind==R.ROOM_CURSE or kind==R.ROOM_SECRET
            or kind==R.ROOM_SUPERSECRET then return false end
    end
    return found
end

local function walls(s,room,level,goals)
    if s.index<0 or s.index>=169 or s.racing or s.room==R.ROOM_BOSS
        or room:GetRoomShape()~=RoomShape.ROOMSHAPE_1x1 then return end
    local red=active(s,C.COLLECTIBLE_RED_KEY)
        or (s.route~="Beast" and card(s,Card.CARD_CRACKED_KEY))
    local spend=bomb(s,s.reserveBombs)
    if not spend and not red then return end
    for j,d in ipairs(directions) do
        local slot=j-1
        local door=room:GetDoor(slot)
        local n,kind,visits=neighbor(level,s.index,d)
        if n and visits==0 and not (door and door:IsOpen()) then
            local pos=room:GetDoorSlotPosition(slot)
            local x,y=pos.X-40*d[1],pos.Y-40*d[2]
            if spend and (kind==R.ROOM_SECRET or kind==R.ROOM_SUPERSECRET) then
                candidate(s,goals,x,y,kind==R.ROOM_SECRET and "Secret" or "Super secret",
                    "wall"..slot,60,spend)
            elseif red and not door and not kind and bridge(level,n) then
                candidate(s,goals,x,y,"Red key","wall"..slot,55,red)
            end
        end
    end
end

function O.grid(s,map,goals,i,pos,kind,variant)
    if not s or not s.autoUse then return end
    local floor=s.progress.floor
    if kind==G.GRID_SPIKES and s.room==R.ROOM_SACRIFICE and not s.racing then
        local cap=s.route=="Mega" and 7 or 3
        if not s.flat and not floor.unknown and floor.sacrifices<cap and s.role.canDonate
            and s.role.hp>=8 and candidate(s,goals,pos.X,pos.Y,"Sacrifice",
                "spike"..floor.sacrifices,66,{resource="hp",sacrifice=true}) then
            map.cells[i]={x=pos.X,y=pos.Y}
        else map.cells[i]=nil end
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
    elseif kind==G.GRID_PRESSURE_PLATE and variant==3 and s.route=="Mother"
        and s.alt and s.fragment1 and not s.fragment2 then
        candidate(s,goals,pos.X,pos.Y,"Rail switch","rail"..i,5,{touch=true})
    elseif kind==G.GRID_PRESSURE_PLATE and variant==2 and s.greed and s.wave<s.waveLimit then
        candidate(s,goals,pos.X,pos.Y,"Next wave","wave"..s.wave,75,{touch=true})
    end
end

function O.room(s,room,level,goals)
    if not s or not s.autoUse then return end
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
            elseif s.route=="Mother" and door.TargetRoomIndex==GridRooms.ROOM_SECRET_EXIT_IDX
                and (s.stage==3 or s.stage==4) and s.fragment1 then
                local key="mines"..slot
                local first=s.progress.floor.tried[s.index.."/"..key]
                local use=bomb(s,first and 0 or 1)
                if use then candidate(s,goals,x,y,"Mines door",first and key.."b" or key,52,use) end
            end
        end
    end
end

local function retreat(map,goals,goal,p,range)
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
    if goal.action.source=="Bomb" then x,y=p.x,p.y end
    local best,cost=nil,math.huge
    for _,node in pairs(seen) do
        local c=node.cell
        local distance=(c.x-x)^2+(c.y-y)^2
        if distance>=range^2 and node.steps<cost then
            best,cost=c,node.steps
        end
    end
    if best and (goal.action.source~="Bomb" or cost*40<=p.speed*40) then
        return {key="Retreat",label="Retreat",x=best.x,y=best.y,collect=true}
    end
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
            if paid and pending.sacrifice then floor.sacrifices=floor.sacrifices+1 end
            floor.tried[pending.key]=true
            fight.payment=nil
            fight.retreat,fight.untilFrame=pending.retreat,frame+35
        end
    end
    if fight.retreat and frame<fight.untilFrame then return fight.retreat end
    local a=goal and goal.action
    if not a then return goal end
    local distance=(p.x-goal.x)^2+(p.y-goal.y)^2
    if a.resource then
        if distance<=52^2 and not fight.payment then
            local away=retreat(map,goals,goal,p,85)
            if not away then floor.tried[goal.key]=true return end
            fight.payment={resource=a.resource,before=balance(s,a.resource),key=goal.key,
                sacrifice=a.sacrifice,stop=frame+24,retreat=away}
        end
    elseif distance<=14^2 then
        floor.tried[goal.key]=true
        if a.touch then return goal end
        if a.source=="Bomb" then
            local away=retreat(map,goals,goal,p,145)
            if not away then return end
            fight.retreat,fight.untilFrame=away,frame+55
        end
        a.kind=goal.label
        fight.nextUse=frame+8
        return goal,a
    end
    return goal
end

return O
