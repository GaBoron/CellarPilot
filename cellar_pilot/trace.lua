-- Record the inputs we actually requested and a checksum of the observed
-- trajectory. This never feeds recorded input back into the live run.
local Trace={}
local frames,signature,seed,buttons=0,0,nil,{}
local function emit()
    if frames==0 then return end
    Isaac.DebugString("[PilotTrace] "..seed.." "..frames.." "..signature.." "..table.concat(buttons))
    buttons={}
end

function Trace.close()
    if #buttons>0 then emit() end
    frames,signature,seed=0,0,nil
end

function Trace.step(game,held,route)
    if not game.GetSeeds then return end
    local p=Isaac.GetPlayer(0)
    local level=game:GetLevel()
    if not seed then
        seed=game:GetSeeds():GetStartSeed()
        Isaac.DebugString(table.concat({"[PilotTrace] start",seed,p:GetPlayerType(),game.Difficulty,
            p:GetActiveItem(0),route,game:GetFrameCount()}," "))
    end
    local mask=0
    for i=0,11 do if held[i] then mask=mask | (1<<i) end end
    local hp=p:GetHearts()+p:GetSoulHearts()
    frames=frames+1
    buttons[#buttons+1]=string.format("%03x",mask)
    signature=(signature*31+mask*997+math.floor(p.Position.X*10)*311+
        math.floor(p.Position.Y*10)*173+hp*89+level:GetCurrentRoomIndex()*11+level:GetStage()) & 0x7fffffff
    if #buttons==90 then emit() end
end
return Trace
