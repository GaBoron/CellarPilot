local Nav = {}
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
    local seen = {[start] = {steps=0, cell=map.cells[start]}}
    local queue = {start}
    local head = 1
    while head <= #queue do
        local i = queue[head]
        head = head + 1
        local node = seen[i]
        for _, j in ipairs(node.cell.links) do
            if map.cells[j] and not seen[j] then
                seen[j] = {steps=node.steps+1, first=node.first or map.cells[j], cell=map.cells[j]}
                queue[#queue+1] = j
            end
        end
    end
    return seen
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

-- Search the observed room graph for the nearest unexplored branch.
-- Entering a large room through different cells still uses its SafeGridIndex.
function Nav.chooseDoor(graph, current, doors, hasKey)
    graph[current] = doors
    local visited = {[current]=true}
    local queue = {{id=current, depth=0}}
    local best, score = nil, math.huge
    local head = 1
    while head <= #queue do
        local entry = queue[head]
        head = head + 1
        for _, door in ipairs(graph[entry.id]) do
            local id = door.id
            -- Keep locked branches in memory when a key is found elsewhere.
            if not visited[id] and (not door.locked or hasKey) then
                local first = entry.first or door
                if graph[id] then
                    visited[id] = true
                    queue[#queue+1] = {id=id, depth=entry.depth+1, first=first}
                else
                    local cost = door.rank + entry.depth * 3
                    if cost < score then score, best = cost, first end
                end
            end
        end
    end
    return best
end

return Nav
