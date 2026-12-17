-- Price an obstacle by what removing it
-- actually connects to the player's side of the room.
local Nav=include("navigation")
local O=include("opportunities")
local Strategy=include("strategy")
local Obstacles={}
local G=GridEntityType

local function record(map,i,pos,kind,variant)
    map.blocks[i]={i=i,x=pos.X,y=pos.Y,kind=kind,variant=variant}
end

function Obstacles.grid(map,i,pos,kind,variant,collision)
    if collision==GridCollisionClass.COLLISION_NONE then return end
    if kind==G.GRID_ROCK then record(map,i,pos,"rock",variant)
    elseif kind==G.GRID_ROCKT then record(map,i,pos,"tinted",variant)
    elseif kind==G.GRID_ROCK_SS then record(map,i,pos,"super",variant)
    elseif kind==G.GRID_POOP then record(map,i,pos,"poop",variant)
    elseif kind==G.GRID_LOCK then record(map,i,pos,"lock",variant) end
end

function Obstacles.entity(map,e,kind)
    local pos=e.Position
    record(map,Nav.index(map,pos.X,pos.Y),pos,kind,e.Variant)
end

local function neighbors(map,i)
    return {i+1,i-1,i+map.width,i-map.width}
end

local function rewards(s,map,seen,goals,doors)
    local worth={}
    local function mark(g,rank)
        local i=Nav.index(map,g.x,g.y)
        if seen[i] then return end
        local function price(j) worth[j]=math.min(worth[j] or 100,rank) end
        price(i)
        if not map.cells[i] then return end
        for j in pairs(Nav.reachable(map,g)) do
            for _,k in ipairs(neighbors(map,j)) do
                if map.blocks[k] then price(k) end
            end
        end
    end
    for _,g in ipairs(goals) do
        if not g.action then mark(g,g.collect and g.rank or 3) end
    end
    for _,d in ipairs(doors) do
        local tier=Strategy.roomTier(d,s,false)
        if tier and (not d.locked or s.unlock) then mark(d,tier+5) end
    end
    return worth
end

local function clearance(map,c)
    local distance=math.huge
    for _,b in ipairs(map.tnt) do
        distance=math.min(distance,(b.x-c.x)^2+(b.y-c.y)^2)
    end
    return math.sqrt(distance)
end

-- Only fire on TNT when it actually blocks the switch. Find an approach
-- from the plate side, and price nearby barrels as potential chain hits.
local function switchShot(map,seen,p)
    local canRisk=p.shield or (p.hp>=4 and not p.role.fragile)
    if p.role.twins then canRisk=p.hp>=4 and (p.partnerHp or 0)>=3 end
    local behind,barrels={},{}
    for i,plate in pairs(map.plates) do
        if seen[i] then return end
        for j in pairs(Nav.reachable(map,plate)) do behind[j]=true end
    end
    for _,b in ipairs(map.tnt) do barrels[Nav.index(map,b.x,b.y)]=b end
    local best,score=nil,math.huge
    for i in pairs(barrels) do
        local opens=false
        for _,j in ipairs(neighbors(map,i)) do if behind[j] then opens=true end end
        if opens then
            for _,step in ipairs({1,-1,map.width,-map.width}) do
                for n=1,math.floor(p.reach/40) do
                    local j=i+step*n
                    if map.solid[j]~=false or barrels[j] then break end
                    if seen[j] and n>=3 then
                        local c=seen[j].cell
                        local risk=math.max(0,118-clearance(map,c))
                        local cost=risk*8+seen[j].steps*2-n*5
                        if cost<score and (risk==0 or canRisk) then
                            local dir=step>0 and -1 or 1
                            local horizontal=math.abs(step)==1
                            best={x=c.x,y=c.y,sx=horizontal and dir or 0,sy=horizontal and 0 or dir,barrel=i}
                            score=cost
                        end
                    end
                end
            end
        end
    end
    return best
end

-- A distant target can light another barrel next to the firing lane.
-- Step away as soon as the tear is on its way, then reassess the path.
function Obstacles.plate(map,seen,p,fight,frame)
    if #map.tnt==0 or p.incoming or map.nearBomb or p.detached then return end
    local retreat=fight.afterShot
    if retreat and frame<retreat.untilFrame and seen[retreat.index] then
        return seen[retreat.index].cell
    end
    local best=switchShot(map,seen,p)
    if best and p.tears and (p.x-best.x)^2+(p.y-best.y)^2<15^2 then
        for _,tear in ipairs(p.tears) do
            if tear.vx*best.sx+tear.vy*best.sy>0 and (tear.x-p.x)^2+(tear.y-p.y)^2<40^2 then
                local gap=clearance(map,p)
                local stop
                for i,node in pairs(seen) do
                    if node.steps<=2 then
                        local d=clearance(map,node.cell)-node.steps*4
                        if d>gap then gap,stop=d,i end
                    end
                end
                if stop then
                    fight.afterShot={index=stop,untilFrame=frame+32}
                    return seen[stop].cell
                end
            end
        end
    end
    return best
end

local function shoot(s,map,seen,goals,p,b,label,rank)
    local best,score=nil,math.huge
    for _,step in ipairs({1,-1,map.width,-map.width}) do
        for n=1,math.floor(p.reach/40) do
            local i=b.i+step*n
            if map.solid[i]~=false or map.blocks[i] then break end
            local node=seen[i]
            -- Keep ordinary drops local. A blocked path, gold or healing
            -- still justifies crossing the room to find a firing lane.
            if node and (rank<72 or node.steps<=3) and (n>=2 or b.kind=="poop") then
                local c=node.cell
                local cost=node.steps*20+math.abs(n-3)*9
                if cost<score then
                    local horizontal=math.abs(step)==1
                    local dir=step>0 and -1 or 1
                    best={x=c.x,y=c.y,sx=horizontal and dir or 0,sy=horizontal and 0 or dir,
                        rank=rank,key="clear"..b.i,label=label,collect=true}
                    score=cost
                end
            end
        end
    end
    if best then goals[#goals+1]=best end
end

local function approach(s,map,seen,goals,b,label,rank,use,key)
    for _,i in ipairs(neighbors(map,b.i)) do
        local node=seen[i]
        if node then
            local c=node.cell
            if use then
                O.candidate(s,goals,c.x,c.y,label,key,rank,use)
            else
                goals[#goals+1]={x=c.x,y=c.y,dx=(b.x-c.x)/40,dy=(b.y-c.y)/40,
                    rank=rank,key=key,label=label,collect=true}
            end
        end
    end
end

function Obstacles.plan(s,map,seen,goals,doors,p)
    if not s.autoUse or s.lowGate then return end
    if s.progress.bank=="Spend" and s.room==RoomType.ROOM_SHOP and not s.greed and not s.racing then
        for _,item in ipairs(s.pedestals) do
            local cfg=not s.blind and Isaac.GetItemConfig():GetCollectible(item.SubType)
            local short=item.Price-s.coins
            if cfg and short>0 and short<=6 and cfg.Type~=ItemType.ITEM_ACTIVE
                and Strategy.buyItem(item.SubType,s,cfg) then
                for _,e in ipairs(map.bystanders) do
                    if e.Variant==8 then
                        local use=O.bomb(s,s.reserveBombs+1)
                        if use then
                            use.bank=e.InitSeed
                            local block={i=Nav.index(map,e.Position.X,e.Position.Y)}
                            approach(s,map,seen,goals,block,"Bank for item",65,use,"bank"..e.InitSeed)
                        end
                    end
                end
            end
        end
    end
    if not next(map.blocks) then return end
    local worth=rewards(s,map,seen,goals,doors)
    local floor=s.progress.floor
    local spare=s.reserveBombs+(s.seekSuper and 1 or 0)
    for i,b in pairs(map.blocks) do
        local rank=worth[i]
        local needed=rank and rank<=24
        local freeTime=not s.racing and not map.pursued and not map.nearBomb and not p.incoming
        local key="block"..i
        if b.kind=="poop" or (b.kind=="fire" and b.variant<=1) then
            local poop=b.kind=="poop"
            local red=poop and b.variant==1
            local rainbow=poop and b.variant==4
            local valuable=poop and (b.variant==3 or s.player:HasTrinket(TrinketType.TRINKET_PETRIFIED_POOP))
            local heal=rainbow and s.role.red<s.role.maxRed and not s.role.preserve
            if not red and (needed or (freeTime and (not rainbow or heal)))
                and not s.player:HasCollectible(CollectibleType.COLLECTIBLE_FIRE_MIND)
                and not s.player:HasWeaponType(WeaponType.WEAPON_BOMBS) then
                shoot(s,map,seen,goals,p,b,poop and "Clear poop" or "Extinguish",
                    heal and 6 or needed and 41 or valuable and 46 or 72)
            end
        elseif b.kind=="lock" then
            if needed and (s.freeDoor or s.spareKey) then
                approach(s,map,seen,goals,b,"Key block",45,nil,key)
            end
        else
            local label,reserve,priority
            if b.kind=="stoneChest" and freeTime then
                label,reserve,priority="Stone chest",spare,55
            elseif b.kind=="tinted" or b.kind=="super" then
                local twice=b.kind=="super"
                local second=twice and floor.tried[s.index.."/"..key]
                if second then key=key.."b" end
                label=twice and "Super tinted" or "Tinted rock"
                reserve=spare+(twice and not second and 1 or 0)
                priority=second and 43 or 53
            elseif b.kind=="rock" and needed then
                label,reserve,priority="Open path",rank<=10 and s.reserveBombs or spare,48
            elseif b.kind=="fire" and (b.variant==2 or b.variant==3)
                and (needed or (freeTime and s.role.hp<=6 and s.bombs>spare+2)) then
                label,reserve,priority="Fire path",spare,64
            elseif b.kind=="keeper" and freeTime and not floor.keeper and not floor.bossCleared
                and s.stage>=2 and s.stage<=8 and not s.greed
                and not Game():GetLevel():GetStateFlag(LevelStateFlag.STATE_SHOPKEEPER_KILLED_LVL) then
                label,reserve,priority="Shopkeeper",spare+1,68
            end
            local use=label and O.bomb(s,reserve)
            if use then
                use.keeper=b.kind=="keeper"
                approach(s,map,seen,goals,b,label,priority,use,key)
            end
        end
    end
end

return Obstacles
