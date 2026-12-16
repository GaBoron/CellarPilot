-- Decisions that depend on both sides of a door. Re-read door state
-- after an explosion or a health change before attempting to cross.
local Gates={}
local R,C=RoomType,CollectibleType
local offsets={-1,-13,1,13}

function Gates.neighbor(level,i,slot)
    if i<0 or i>=169 then return end
    if (slot==0 and i%13==0) or (slot==2 and i%13==12) then return end
    local n=i+offsets[slot+1]
    if n<0 or n>=169 then return end
    local desc=level:GetRoomByIdx(n)
    return n,desc and desc.Data and desc.Data.Type,desc
end

local function survey(level,floor)
    floor.secret,floor.hosts={},{}
    for i=0,168 do
        local desc=level:GetRoomByIdx(i)
        local kind=desc and desc.Data and desc.Data.Type
        if kind==R.ROOM_SECRET or kind==R.ROOM_SUPERSECRET then
            for d=0,3 do
                local j,t,other=Gates.neighbor(level,i,d)
                if kind==R.ROOM_SUPERSECRET and t==R.ROOM_DEFAULT then
                    floor.hosts[other.SafeGridIndex or j]=i
                elseif kind==R.ROOM_SECRET and t then
                    floor.secret[other.SafeGridIndex or j]=i
                end
            end
        end
    end
end

local function recovery(s)
    local player=s.player
    return (player:GetActiveItem(0)==C.COLLECTIBLE_YUM_HEART and not player:NeedsCharge(0))
        or (player:GetCard(0)==Card.CARD_SUN and not player:HasCollectible(C.COLLECTIBLE_ECHO_CHAMBER))
end

function Gates.scan(s,level,room,entities)
    local floor=s.progress.floor
    if not floor.hosts then survey(level,floor) end
    if s.mirror or s.greed then return end
    if s.autoUse and not s.racing and not s.role.critical
        and (s.bombs>s.reserveBombs or s.player:HasGoldenBomb()) then
        for host,id in pairs(floor.hosts) do
            if (level:GetRoomByIdx(id).VisitedCount or 0)==0 and not floor.checkedSuper then
                s.seekSuper=host
            end
        end
    end
    if s.room==R.ROOM_SUPERSECRET then floor.checkedSuper=true end
    if s.room==R.ROOM_CHALLENGE then floor.paidGate=nil end
    if not s.autoUse or s.racing or s.room~=R.ROOM_DEFAULT then return end
    for slot=0,7 do
        local door=room:GetDoor(slot)
        if door and door.TargetRoomType==R.ROOM_CHALLENGE then
            local id=door.TargetRoomIndex
            local desc=level:GetRoomByIdx(id)
            if not desc or not desc.Data or (desc.VisitedCount or 0)>0 then return end
            if desc.Data.Subtype~=1 then
                s.normalGate=not door:IsOpen()
                return
            end
            local role=s.role
            if role.fragile or role.preserve or s.player.Damage<4 or not recovery(s) then return end
            if role.hp==2 and (door:IsOpen() or (floor.paidGate==id and Game():GetFrameCount()<floor.gateUntil)) then
                s.lowGate=id
                return
            end
            -- One predictable half-heart payment, never standing in a trap.
            -- Require an immediate heal to spend on the other side.
            if floor.secret[id] or role.hp~=3 or role.red~=3 or s.stage>=7 or door:IsOpen()
                or s.player:HasCollectible(C.COLLECTIBLE_CURSE_OF_THE_TOWER)
                or s.player:HasCollectible(C.COLLECTIBLE_BLOOD_OATH)
                or role.id==PlayerType.PLAYER_MAGDALENE_B then return end
            for _,e in ipairs(entities) do
                if e.Type==EntityType.ENTITY_SLOT and (e.Variant==2 or e.Variant==5)
                    and not floor.tried[s.index.."/slot"..e.InitSeed] then
                    s.lowGate,s.payAt=id,e.InitSeed
                    return
                end
            end
        end
    end
end

function Gates.side(s,kind)
    if s.room~=R.ROOM_SECRET then return false end
    if kind==R.ROOM_CURSE then return true end
    if kind==R.ROOM_CHALLENGE then
        return not s.role.fragile and s.role.hp>=4 and s.player.Damage>=3.5
    end
    return (kind==R.ROOM_TREASURE or kind==R.ROOM_PLANETARIUM) and not s.unlock
end

return Gates
