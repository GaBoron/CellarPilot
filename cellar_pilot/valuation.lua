-- Marginal utility in quality points. Evaluate the same offer for taking,
-- buying and rerolling; permission to spend is decided separately.
local Valuation={}
local Catalog=include("catalog")
local Effects=include("effects")
local C=CollectibleType
local min,max=math.min,math.max

local function blastSafe(p)
    return p:HasCollectible(C.COLLECTIBLE_PYROMANIAC) or p:HasCollectible(C.COLLECTIBLE_HOST_HAT)
end

local function tagged(cfg,tag)
    return cfg and cfg.HasTags and cfg:HasTags(tag)
end

local function boostsFamiliars(p)
    return p:GetActiveItem(0)==C.COLLECTIBLE_BOX_OF_FRIENDS or p:HasCollectible(C.COLLECTIBLE_BFFS)
end

-- A description can mention multiple triggers for the same payoff. Cap
-- each group so verbose descriptions don't outweigh a simpler upgrade.
function Valuation.benefit(e,s)
    local p,r=s.player,s.role
    local attack,defense,economy,cost=0,0,0,0
    if e.damage and not e.damageDown then attack=attack+(p.Damage<3.5 and 2 or 1) end
    if e.tears and not e.tearsDown and (p.MaxFireDelay or 10)>11 then attack=attack+1 end
    if e.range and not e.rangeDown and p.TearRange<200 then attack=attack+1 end
    if e.speed and not e.speedDown and p.MoveSpeed<0.9 then defense=defense+1 end
    if e.luck and not e.luckDown and (p.Luck or 0)<0 then attack=attack+1 end
    if e.homing and not Effects.hasHoming(p) then attack=attack+1 end
    if e.piercing or (e.spectral and not r.flying) or e.freeze then attack=attack+1 end
    if e.familiar and boostsFamiliars(p) then attack=attack+2 end
    if e.summon and p:HasCollectible(C.COLLECTIBLE_HIVE_MIND) then attack=attack+1 end
    if (e.slow or e.poison or e.charm or e.roomDamage) and p.Damage<3.5 then attack=attack+1 end
    if e.shotSpeed and p.ShotSpeed<0.9 then attack=attack+1 end
    if e.flight and not r.flying then defense=defense+1 end
    if e.revive or e.shield or e.orbital then defense=defense+(r.critical and 2 or 1) end
    if e.resist and not r.lost and not p:HasCollectible(C.COLLECTIBLE_WAFER) then
        defense=defense+(s.stage>=7 and 2 or 1)
    end
    if not (r.keeper or r.lost) then
        local red=(e.heal or e.health) and not e.healthDown and not r.preserve and r.maxRed>0
        if (red and r.red<r.maxRed) or (e.soul and not r.soulCharge) then
            defense=defense+(r.critical and 2 or 1)
        end
    end
    if e.coin and not e.coinTrigger and (r.keeper or s.coins<15) then economy=economy+(r.keeper and 2 or 1) end
    if e.key and not e.keyTrigger and s.seekKey then economy=economy+1 end
    if e.bomb and not e.bombTrigger and s.bombs<=s.reserveBombs then economy=economy+1 end
    if e.recharge and p:GetActiveItem(0)>0 and p:NeedsCharge(0) then economy=economy+1 end
    if (e.angel and s.route=="Mega" and not s.keyComplete) or (e.devil and s.route=="Dark") then
        economy=economy+1
    end
    if e.reveal and s.racing then economy=economy+1 end
    if e.secrets and not s.racing and not s.greed then economy=economy+1 end
    if e.shop and s.coins>=15 and s.stage<=6 then economy=economy+1 end
    if e.loss or e.selfDamage or e.healthDown then cost=cost+(r.fragile and 3 or 1) end
    if e.explosion and not e.blastResist and not blastSafe(p) then
        cost=cost+(e.selfDamage and 4 or 1)
    end
    if e.speedDown and p.MoveSpeed<=1 then cost=cost+1 end
    if e.rangeDown and p.TearRange<220 then cost=cost+1 end
    if e.teleport or e.curse then cost=cost+1 end
    if e.distorted or e.autoUse then cost=cost+4 end
    return min(3,min(attack,2)+min(defense,2)+min(economy,2))-cost
end

local function usable(id,s)
    return Effects.active[id] or id==C.COLLECTIBLE_RED_KEY
        or (id==C.COLLECTIBLE_DADS_KEY and s.route=="Mega")
end

local function activeValue(id,s,cfg)
    local effect=Effects.active[id]
    if id==C.COLLECTIBLE_DADS_KEY and s.route=="Mega" and not s.keyComplete then return 8 end
    if id==C.COLLECTIBLE_RED_KEY then return 5 end
    if not effect then return cfg.Quality or 0 end
    local value=cfg.Quality or 0
    local r=s.role
    if effect.reroll then return max(5,value) end
    if effect.duplicate and r.id==PlayerType.PLAYER_LILITH then return 7 end
    if effect.coin and r.keeper then return 7 end
    if effect.shield and r.fragile then return 7 end
    if effect.red and not (r.lost or r.keeper or r.preserve) and r.maxRed>0 then
        return max(value,r.critical and 6 or 3)
    end
    if not (r.lost or r.keeper or r.soulCharge) and (effect.soul or effect.black) then
        return max(value,r.critical and 6 or 4)
    end
    return value+Valuation.benefit(Catalog.read("item",id),s)
end

-- Some attack replacements conflict with the cardinal shot planner. A
-- high quality alone cannot make a close-range explosion safe.
local function unsafe(id,p)
    if id==C.COLLECTIBLE_DEAD_CAT then return p:GetMaxHearts()>2 end
    if id==C.COLLECTIBLE_CURSED_EYE then return not p:HasCollectible(C.COLLECTIBLE_BLACK_CANDLE) end
    if id==C.COLLECTIBLE_MARKED or id==C.COLLECTIBLE_MISSING_NO or id==C.COLLECTIBLE_EPIC_FETUS
        or id==C.COLLECTIBLE_STRAW_MAN or id==C.COLLECTIBLE_ISAACS_HEART then
        return true
    end
    if id==C.COLLECTIBLE_CURSE_OF_THE_TOWER or id==C.COLLECTIBLE_DR_FETUS
        or id==C.COLLECTIBLE_IPECAC or id==C.COLLECTIBLE_NUMBER_TWO then return not blastSafe(p) end
end

function Valuation.value(id,s,cfg)
    if cfg.Type==ItemType.ITEM_ACTIVE then return activeValue(id,s,cfg) end
    if unsafe(id,s.player) then return -10 end
    local tags=Catalog.read("item",id)
    local extra=Valuation.benefit(tags,s)
    if cfg.Type==ItemType.ITEM_FAMILIAR and not tags.familiar and boostsFamiliars(s.player) then
        extra=extra+2
    end
    -- Direct grants and inferred effects can describe the same bonus.
    local grant=Effects.passiveValue(id,s,cfg)
    local points=max(0,grant,extra)+min(0,grant,extra)
    if tagged(cfg,ItemConfig.TAG_GUPPY) then points=max(points,1) end
    if s.role.keeper and tagged(cfg,ItemConfig.TAG_NO_KEEPER) then points=points-2 end
    if s.role.lost and tagged(cfg,ItemConfig.TAG_NO_LOST_BR) then points=points-2 end
    return (cfg.Quality or 0)+points
end

-- Prices use full hearts. The live role tracks half hearts. Always budget
-- the posted price even if some of the red containers are empty.
local price=PickupPrice
local trades={
    [price.PRICE_ONE_HEART]={2,0},
    [price.PRICE_TWO_HEARTS]={4,0},
    [price.PRICE_THREE_SOULHEARTS]={0,6},
    [price.PRICE_ONE_HEART_AND_TWO_SOULHEARTS]={2,4},
    [price.PRICE_ONE_SOUL_HEART]={0,2},
    [price.PRICE_TWO_SOUL_HEARTS]={0,4},
    [price.PRICE_ONE_HEART_AND_ONE_SOUL_HEART]={2,2}
}

function Valuation.dealCost(s,cost)
    if s.room~=RoomType.ROOM_DEVIL or s.lowGate or s.greed then return end
    if s.route~="Auto" and s.route~="Dark" and s.route~="Satan" then return end
    local r=s.role
    if r.full or r.craft or r.twins then return end
    if cost==price.PRICE_FREE then return 0 end
    local trade=trades[cost]
    if not trade or r.fragile or r.preserve then return end
    local red,soul=trade[1],trade[2]
    if (red>0 and r.maxRed<=red) or r.soul<soul then return end
    local reserve=s.route=="Auto" and 6 or 5
    if r.hp-red-soul>=reserve then return red+soul end
end

function Valuation.equip(id,s,cfg)
    if not s.autoUse or s.lowGate or not usable(id,s) then return end
    local p=s.player
    local held=p:GetActiveItem(0)
    local value=activeValue(id,s,cfg)
    if held==0 then return 15-value,"Equip" end
    if held==id or held==C.COLLECTIBLE_D6 or held==C.COLLECTIBLE_RED_KEY
        or not usable(held,s) or p:HasCollectible(C.COLLECTIBLE_SCHOOLBAG) then return end
    local current=Isaac.GetItemConfig():GetCollectible(held)
    if not current or tagged(current,ItemConfig.TAG_QUEST) then return end
    -- Require a clear gain. The old active reappears on the pedestal.
    if value>=activeValue(held,s,current)+2 then return 15-value,"Upgrade active" end
end

return Valuation
