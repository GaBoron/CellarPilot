local Trinkets={}
local Catalog=include("catalog")
local Valuation=include("valuation")
local T=TrinketType
-- Stable baselines for effects whose magnitude or unusual interactions
-- are not represented by the generic tags.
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
    if id==0 then return end
    if id==T.TRINKET_STRANGE_KEY and (s.route=="Hush" or s.route=="Void") and s.stage<=8 then
        return 15
    end
    if id==T.TRINKET_FILIGREE_FEATHERS and s.route=="Mega" and not s.keyComplete then return end
    local value=base[id]
    if id==T.TRINKET_PAPER_CLIP then value=s.keys<2 and 7 or 4 end
    if id==T.TRINKET_PERFECTION then value=s.role.lost and 10 or 5 end
    if id==T.TRINKET_SWALLOWED_PENNY then value=s.role.keeper and 10 or 3 end
    if id==T.TRINKET_STORE_CREDIT then value=s.coins<15 and 7 or 4 end
    if id==T.TRINKET_JUDAS_TONGUE then value=s.route=="Dark" and 7 or 2 end
    if id==T.TRINKET_HOLY_CROWN then value=not s.dark and 6 or 2 end
    if id==T.TRINKET_BLOODY_CROWN or id==T.TRINKET_SILVER_DOLLAR then value=s.stage<=8 and 5 or 1 end
    if id==T.TRINKET_SAFETY_SCISSORS then value=6 end
    local e=Catalog.read("trinket",id)
    if not value and e.known then
        -- Losing room position, changing carried items or breaking shot
        -- prediction can cost more than an incidental stat increase.
        if e.teleport or e.reroll or e.loss or e.selfDamage or e.distorted or e.autoUse or id==T.TRINKET_TICK
            or id==T.TRINKET_CRACKED_DICE or id==T.TRINKET_SUPER_MAGNET or id==T.TRINKET_MOMS_TOENAIL
            or id==T.TRINKET_LEFT_HAND then return end
        value=1
        if e.damage or e.tears or e.shield or e.revive then value=4
        elseif e.familiar or e.piercing or e.homing or e.spectral or e.orbital or e.flight then value=3
        elseif e.coin or e.bomb or e.key or e.soul or e.luck or e.supplies or e.summon
            or e.recharge or e.shop or e.reveal or e.secrets then value=2 end
        if e.risk then value=value-2 end
    end
    if not value then return end
    value=value+Valuation.benefit(e,s)
    if value<1 then return end
    return value+((raw & T.TRINKET_GOLDEN_FLAG)~=0 and 2 or 0)
end
Trinkets.score=score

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
    if slots~=1 or player:GetTrinket(0)==T.TRINKET_TICK then return end
    local current=score(player:GetTrinket(0),s)
    if current and value>=current+2 then return 30-value,"Upgrade trinket" end
end
return Trinkets
