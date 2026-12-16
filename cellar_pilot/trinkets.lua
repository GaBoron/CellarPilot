local Trinkets={}
local T=TrinketType
local base={
    [T.TRINKET_CURVED_HORN]=8,[T.TRINKET_CANCER]=8,[T.TRINKET_CRACKED_CROWN]=7,
    [T.TRINKET_BRAIN_WORM]=6,[T.TRINKET_WOODEN_CROSS]=6,[T.TRINKET_CRYSTAL_KEY]=6,
    [T.TRINKET_FLAT_FILE]=6,[T.TRINKET_CALLUS]=4,[T.TRINKET_LUCKY_TOE]=4,
    [T.TRINKET_LUCKY_ROCK]=3,[T.TRINKET_GOLDEN_HORSE_SHOE]=4,[T.TRINKET_MOMS_PEARL]=4,
    [T.TRINKET_GILDED_KEY]=4,[T.TRINKET_LUCKY_SACK]=4,[T.TRINKET_MATCH_STICK]=3,
    [T.TRINKET_PETRIFIED_POOP]=3,[T.TRINKET_AAA_BATTERY]=4,[T.TRINKET_WATCH_BATTERY]=3,
    [T.TRINKET_FLAT_PENNY]=4,[T.TRINKET_BLOODY_PENNY]=4,[T.TRINKET_BURNT_PENNY]=3,
    [T.TRINKET_COUNTERFEIT_PENNY]=4,[T.TRINKET_BLESSED_PENNY]=6,
    [T.TRINKET_CHARGED_PENNY]=4,[T.TRINKET_LIBERTY_CAP]=3,[T.TRINKET_MOMS_LOCKET]=3,
    [T.TRINKET_MAGGYS_FAITH]=4,[T.TRINKET_BABY_BENDER]=3,[T.TRINKET_BIBLE_TRACT]=2,
    [T.TRINKET_SAFETY_CAP]=2,[T.TRINKET_MISSING_POSTER]=5
}

local function score(raw,s)
    local id=raw & T.TRINKET_ID_MASK
    local value=base[id]
    if id==T.TRINKET_PAPER_CLIP then value=s.keys<2 and 7 or 4 end
    if id==T.TRINKET_PERFECTION then value=s.role.lost and 10 or 5 end
    if id==T.TRINKET_SWALLOWED_PENNY then value=s.role.keeper and 10 or 3 end
    if id==T.TRINKET_STORE_CREDIT then value=s.coins<15 and 7 or 4 end
    if id==T.TRINKET_JUDAS_TONGUE then value=s.route=="Dark" and 7 or 2 end
    if id==T.TRINKET_HOLY_CROWN then value=not s.dark and 6 or 2 end
    if id==T.TRINKET_BLOODY_CROWN or id==T.TRINKET_SILVER_DOLLAR then value=s.stage<=8 and 5 or 1 end
    if not value then return end
    return value+((raw & T.TRINKET_GOLDEN_FLAG)~=0 and 2 or 0)
end

function Trinkets.pick(raw,s)
    local value=score(raw,s)
    if not value or s.lowGate then return end
    local player=s.player
    local slots=player:GetMaxTrinkets()
    local empty=false
    for i=0,slots-1 do
        local held=player:GetTrinket(i)
        if held==raw then return end
        if held==0 then empty=true end
    end
    if empty then return 30-value,"Trinket" end
    -- Never displace an unknown trinket or guess the replacement slot.
    if slots~=1 then return end
    local current=score(player:GetTrinket(0),s)
    if current and value>=current+2 then return 30-value,"Upgrade trinket" end
end
return Trinkets
