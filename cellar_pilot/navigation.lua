local Nav = {}
local Strategy = include("strategy")
local abs, floor = math.abs, math.floor

function Nav.index(map, x, y)
    local col = floor((x - map.x + 20) / 40)
    local row = floor((y - map.y + 20) / 40)
    if col < 0 or col >= map.width or row < 0 then return -1 end
    return row * map.width + col
end

-- One flood per decision serves all possible pickups, doorways and firing lanes.
function Nav.reachable(map, p)
    local start = Nav.index(map, p.x, p.y)
    if not map.cells[start] then
        local best = math.huge
        for i, c in pairs(map.cells) do
            local d = (p.x-c.x)^2 + (p.y-c.y)^2
            if d < best then start, best = i, d end
        end
    end
    if not map.cells[start] then return {} end
    local seen = {[start] = {steps=0, cost=0, cell=map.cells[start]}}
    local queue = {start}
    local head = 1
    while head <= #queue do
        local i = queue[head]
        head = head + 1
        local node = seen[i]
        for _, j in ipairs(node.cell.links) do
            local cell=map.cells[j]
            if cell and (not seen[j] or map.patrol) then
                -- Wall Huggers patrol the perimeter even after clear.
                -- Cross it at the door instead of following it along a wall.
                local cost=node.cost+1+(map.patrol and #cell.links<4 and 4 or 0)
                if not seen[j] or cost<seen[j].cost then
                    seen[j] = {steps=node.steps+1,cost=cost,first=node.first or cell,cell=cell}
                    queue[#queue+1] = j
                end
            end
        end
    end
    return seen
end

-- Only unpressed room switches appear in map.plates. Do not drop the
-- current destination simply because another plate became a step closer.
function Nav.plate(map,seen,p,fight,frame)
    local id=fight.plateFocus
    local node=seen[id]
    local retry=fight.plateRetry or {}
    fight.plateRetry=retry
    if node and map.plates[id] then
        if node.steps<fight.plateSteps then
            fight.plateSteps,fight.plateSince=node.steps,frame
        end
        if frame-fight.plateSince<100 then return map.plates[id] end
        retry[id]=frame+120
    end
    local best,cost=nil,math.huge
    for i,c in pairs(map.plates) do
        if seen[i] and frame>=(retry[i] or 0) then
            local d=seen[i].steps*40+math.sqrt((c.x-p.x)^2+(c.y-p.y)^2)
            if d<cost or (d==cost and i<best) then best,cost=i,d end
        end
    end
    fight.plateFocus=best
    if best then
        fight.plateSteps,fight.plateSince=seen[best].steps,frame
        return map.plates[best]
    end
end

-- Plan as far as the switch, then wait on solid ground for a fresh
-- opening. A retracted spike lasts about 60 updates in a trap room.
function Nav.pulsePlate(map,seen,p,fight,frame)
    local since=fight.pulseSince or {}
    fight.pulseSince=since
    for i,pulse in pairs(map.pulses) do
        since[i]=pulse.down and (since[i] or frame) or nil
        map.cells[i]=pulse.cell
    end
    local future=Nav.reachable(map,p)
    local goal=Nav.plate(map,future,p,fight,frame)
    local here=Nav.index(map,p.x,p.y)
    for i in pairs(map.pulses) do
        if not goal or (not map.pulses[here] and (not since[i] or frame-since[i]>27)) then
            map.cells[i]=nil
        end
    end
    if not goal then return nil,seen end
    local step=future[Nav.index(map,goal.x,goal.y)].first
    if step and not map.cells[Nav.index(map,step.x,step.y)] then
        return map.cells[here],seen
    end
    return goal,future
end

function Nav.waypoint(map, seen, p, goal)
    local node = seen[Nav.index(map, goal.x, goal.y)]
    if not node then return nil end
    local nextCell = node.first
    if not nextCell then return goal end
    -- Align before rounding a corner. Otherwise inertia can wedge the player
    -- against the previous obstacle even when the cell path is valid.
    local here = map.cells[Nav.index(map, p.x, p.y)]
    if here then
        local ox = nextCell.x == here.x and p.x-here.x or 0
        local oy = nextCell.y == here.y and p.y-here.y or 0
        if abs(ox)+abs(oy) > 12 then
            local side = Nav.index(map, nextCell.x+ox*2, nextCell.y+oy*2)
            if not map.cells[side] then return here end
        end
    end
    return nextCell
end

-- Entering from the north can hold a newly loaded trapdoor shut. If the
-- player stands on it without descending, give the lid room and time to
-- open. Only use cells reachable after other exits and items are excluded.
function Nav.trapdoor(map,seen,p,goal,fight,frame)
    if not goal or goal.label~="Descend" then
        fight.hatch=nil
        return goal
    end
    local hatch=fight.hatch
    if not hatch or hatch.key~=goal.key then
        hatch={key=goal.key}
        fight.hatch=hatch
    end
    local dx,dy=abs(p.x-goal.x),p.y-goal.y
    if not hatch.cell then
        if dx>22 or abs(dy)>22 then hatch.arrived=nil return goal end
        hatch.arrived=hatch.arrived or frame
        if frame-hatch.arrived<12 then return goal end
        local best=math.huge
        for i,node in pairs(seen) do
            local c=node.cell
            local x,y=abs(c.x-goal.x),c.y-goal.y
            if (x>=80 or y>=80) and y>=0 and node.steps<=6 then
                local score=node.steps*40+x+y
                if score<best or (score==best and i<hatch.cell) then
                    hatch.cell,best=i,score
                end
            end
        end
        hatch.start=frame
    end
    if dx>56 or dy>56 then hatch.away=hatch.away or frame else hatch.away=nil end
    if not seen[hatch.cell] or frame-hatch.start>90 or (hatch.away and frame-hatch.away>=26) then
        fight.hatch=nil
        return goal
    end
    local c=seen[hatch.cell].cell
    return {x=c.x,y=c.y,key="open:"..goal.key,label="Open trapdoor"}
end

-- Pedestals, solid entities and moving hazards can prevent an otherwise
-- walkable grid step. Temporarily avoid that step, keeping the exit itself.
function Nav.bypass(map,seen,p,goal,fight,frame,stalled)
    local id=Nav.index(map,goal.x,goal.y)
    local node=seen[id]
    local block=fight.block
    if block and (block.key~=goal.key or frame>=block.untilFrame) then
        block,fight.block=nil,nil
    end
    if stalled and not block and node and node.first then
        local step=Nav.index(map,node.first.x,node.first.y)
        if step~=id then
            block={key=goal.key,index=step,untilFrame=frame+45}
            fight.block=block
        end
    end
    if block and map.cells[block.index] and block.index~=Nav.index(map,p.x,p.y) then
        local saved=map.cells[block.index]
        map.cells[block.index]=nil
        local alternate=Nav.reachable(map,p)
        if alternate[id] then return alternate end
        map.cells[block.index]=saved
    end
    return seen
end

-- Cross the midpoint of two static spike tiles. Before committing, brake
-- and cancel lateral drift. Keep the diagonal through the cell boundary.
function Nav.cross(map,node,p,fight)
    local line=fight.cross
    if line then
        local remaining=(line.x-p.x)*line.dx+(line.y-p.y)*line.dy
        if remaining<16 or not map.cells[line.index] or p.hp<line.hp or line.frames<=0 then
            fight.cross=nil
            return 0,0
        end
        line.frames=line.frames-1
        return line.dx,line.dy
    end
    local here=map.cells[Nav.index(map,p.x,p.y)]
    local nextCell=node.first
    if not here or not nextCell then return end
    local dx,dy=(nextCell.x-here.x)/40,(nextCell.y-here.y)/40
    if abs(dx)~=1 or abs(dy)~=1 then return end
    local x,y=p.x+3*p.vx-here.x,p.y+3*p.vy-here.y
    local function brake(delta)
        if abs(delta)<=0.51*p.speed then return 0 end
        return delta>0 and -1 or 1
    end
    local mx,my=brake(x),brake(y)
    if mx~=0 or my~=0 or abs(p.vx)+abs(p.vy)>0.8 then return mx,my end
    if abs(dx*x-dy*y)>p.speed*0.51 then return (dx*x>dy*y and -dx or dx),0 end
    fight.cross={x=nextCell.x,y=nextCell.y,dx=dx,dy=dy,hp=p.hp,frames=32,
        index=Nav.index(map,nextCell.x,nextCell.y)}
    return dx,dy
end

local R=RoomType
local function sideTrip(kind)
    return kind==R.ROOM_CURSE or kind==R.ROOM_CHALLENGE
end

-- A free passage into a side room also forces our return to the secret
-- room. It cannot serve as a route to the rooms beyond the paid exit.
function Nav.returnDoor(graph,doors,state)
    if state.room==R.ROOM_DEFAULT or state.room==R.ROOM_BOSS then return end
    local fallback
    for _,door in ipairs(doors) do
        if graph[door.id] and not door.locked and not door.coinDoor and not sideTrip(door.kind)
            and (not door.branch or door.kind==R.ROOM_BOSS) then
            if door.kind==R.ROOM_DEFAULT or door.kind==R.ROOM_BOSS then return door end
            if not state.mirror then fallback=fallback or door end
        end
    end
    return fallback
end

-- Search the observed room graph for the nearest unexplored branch.
-- Entering a large room through different cells still uses its SafeGridIndex.
function Nav.chooseDoor(graph, current, doors, state)
    graph[current] = doors
    local explore=state.findMirror or not state.racing and not state.greed and not state.ascent and not state.lowGate
        and not state.role.fragile and state.role.hp>=5 and state.stage<=LevelStage.STAGE3_2
    local exitTier=explore and 6 or 4
    -- Never use the spiked exit when a bombed passage is open. This
    -- applies even after the side room is cleared and already in the graph.
    if state.room==RoomType.ROOM_CURSE or state.room==RoomType.ROOM_CHALLENGE then
        for _,door in ipairs(doors) do
            if door.kind==RoomType.ROOM_SECRET and not door.locked then return door,-12 end
        end
    end
    local visited = {[current]=true}
    local queue = {{id=current,ordinary=true}}
    local candidates, needsKey = {}, false
    local head = 1
    while head <= #queue do
        local entry = queue[head]
        head = head + 1
        if entry.first and (entry.id==state.fireRoom or entry.id==state.mirrorRoom) then
            return entry.first,-9
        end
        for _, door in ipairs(graph[entry.id]) do
            local id = door.id
            -- Keep locked branches in memory when a key is found elsewhere.
            if door.side and sideTrip(door.kind) and graph[id] then
                -- Already looted. Never plan through a mandatory return.
            elseif door.kind==RoomType.ROOM_CURSE and not door.side and state.progress.floor.secret[id] then
                -- The secret side is also the only allowed return path.
            elseif door.coinDoor and (state.coins<1 or not state.autoUse) then
                -- This lock consumes a coin, not a key.
            elseif door.locked and not state.unlock and not graph[id] then
                needsKey = state.seekKey
            elseif not visited[id] and (not door.locked or state.unlock) then
                local first = entry.first or door
                if graph[id] then
                    visited[id] = true
                    queue[#queue+1] = {id=id, first=first,ordinary=entry.ordinary
                        and door.kind==RoomType.ROOM_DEFAULT and not door.branch and not door.locked}
                    if graph[id].exit and not doors.exit then
                        candidates[#candidates+1]={door=door,first=first,exit=true}
                    end
                else
                    candidates[#candidates+1] = {door=door, first=first}
                end
            end
        end
    end
    local best, score = nil, math.huge
    for _, route in ipairs(candidates) do
        local tier = route.exit and exitTier or Strategy.roomTier(route.door,state,needsKey)
        if explore and state.stage==LevelStage.STAGE3_2 and route.door.kind==RoomType.ROOM_DEFAULT
            and not route.exit and not route.door.branch then tier=3 end
        if tier and tier < score then score, best = tier, route.first end
    end
    -- An obstructed doorway can disappear from the observed graph until
    -- its room reloads. Before declaring a dead end, recheck known ordinary
    -- rooms once per floor. Never pay, take a branch or chase an ending here.
    if not best and not doors.exit and not doors.busy and state.room==RoomType.ROOM_DEFAULT
        and not state.greed and not state.ascent and not state.mirror and not state.progress.floor.bossCleared then
        graph.reviewed=graph.reviewed or {}
        graph.reviewed[current]=true
        for _,entry in ipairs(queue) do
            if entry.ordinary and not graph.reviewed[entry.id] then return entry.first,8 end
        end
    end
    return best,score,doors.exit and state.room==RoomType.ROOM_BOSS and score<exitTier
end

return Nav
