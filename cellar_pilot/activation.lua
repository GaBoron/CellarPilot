-- Turn effect tags into capabilities that can be triggered with one input.
-- Explicit timings below refine shared effects whose descriptions omit
-- aim, range, charge thresholds or the safety of spending resources.
local Activation={}
local Catalog=include("catalog")
local C,K,P=CollectibleType,Card,PillEffect
local min,abs=math.min,math.abs

local function inferred(kind,t)
    if not t.safe or t.risk or t.selfDamage or t.loss or t.teleport
        or t.explosion or t.reroll or t.curse or t.revive then return end
    if t.convert then return {swarm=true} end
    if t.projectile and t.resist then return {projectileGuard=true} end
    if t.nearby and (t.burst or t.poison) then return {blast=true,nearby=true} end
    if t.nearby and t.projectile then return {push=true} end
    if t.summon or t.familiar then
        if not t.freeze and not t.roomDamage then return {summon=true,roomOnly=t.timed or t.projectile} end
    end
    if t.supplies then
        if t.soul then return {dropSoul=true} end
        if t.heal then return {dropRed=true} end
        return {supplies=true}
    end
    if t.shield then return {shield=true,contact=t.contact} end
    if t.shotSpeed then return {upgrade="shot speed"} end
    local effect={}
    for _,tag in ipairs({"homing","freeze","slow","charm","shield","resist","secrets",
        "reveal","cleanse","recharge","flight","burst","nearby","spawnItem"}) do
        if t[tag] then effect[tag]=true end
    end
    if t.roomDamage then effect.burst=true end
    if t.aim then effect.aimed=true end
    if t.coin or t.key or t.bomb then effect.supplies=true end
    if t.heal then effect.red=2 end
    if t.soul then effect.soul=2 end
    if kind=="pill" then
        for _,tag in ipairs({"tears","luck","speed","range","health","orbital"}) do
            if t[tag] and not t[tag.."Down"] then effect.upgrade=tag end
        end
    elseif t.tears or t.damage then
        effect.boost=true
    end
    if next(effect) then return effect end
end

local function bind(profiles,kind)
    local skipped={}
    setmetatable(profiles,{__index=function(self,id)
        if not id or id<0 or skipped[id] then return end
        local effect=inferred(kind,Catalog.read(kind,id))
        if effect then self[id]=effect else skipped[id]=true end
        return effect
    end})
end

local function group(profiles,effect,...)
    for _,id in ipairs({...}) do profiles[id]=effect end
end

function Activation.extend(active,cards,pills)
    group(active,{push=true},C.COLLECTIBLE_POOP)
    group(active,{slot=true},C.COLLECTIBLE_PORTABLE_SLOT)
    group(active,{gift=true,singleUse=true},C.COLLECTIBLE_ALABASTER_BOX)
    group(active,{convertRed=true},C.COLLECTIBLE_GUPPYS_PAW)
    group(active,{singleTarget=true},C.COLLECTIBLE_MONSTROS_TOOTH)
    group(cards,{afterKills=true},K.CARD_REVERSE_DEATH)
    group(cards,{boost=true,tempHeart=true},K.CARD_REVERSE_EMPRESS)
    group(cards,{shield=true},K.CARD_REVERSE_CHARIOT)
    group(cards,{reroll=true,mayDelete=true,changesDrops=true},K.CARD_SOUL_EDEN)
    group(pills,{shield=true},P.PILLEFFECT_SUNSHINE)
    group(active,{supplies=true},C.COLLECTIBLE_FORTUNE_COOKIE)
    local floorItem={spawnItem=true,singleUse=true}
    group(active,floorItem,C.COLLECTIBLE_MYSTERY_GIFT,C.COLLECTIBLE_EDENS_SOUL)
    group(active,{supplies=true,singleUse=true},C.COLLECTIBLE_BLUE_BOX)
    group(active,{eternal=true},C.COLLECTIBLE_PRAYER_CARD)
    group(active,{rotten=true},C.COLLECTIBLE_YUCK_HEART)
    group(active,{jar=true,partial=true},C.COLLECTIBLE_EVERYTHING_JAR)
    group(active,{heartJar=true},C.COLLECTIBLE_THE_JAR)
    group(active,{store=true},C.COLLECTIBLE_KEEPERS_BOX)
    group(active,{timedGate=true,singleUse=true},C.COLLECTIBLE_MAMA_MEGA)
    local smelt={smelt=true}
    group(active,smelt,C.COLLECTIBLE_SMELTER)
    group(pills,smelt,P.PILLEFFECT_GULP)
    group(pills,{swapResources=true},P.PILLEFFECT_BOMBS_ARE_KEYS)
    group(pills,{supplies=true},P.PILLEFFECT_VURP)
    group(active,{coupon=true},C.COLLECTIBLE_COUPON)
    group(cards,{coupon=true,singleUse=true},K.CARD_CREDIT)
    group(active,{duplicateItems=true,singleUse=true},C.COLLECTIBLE_DIPLOPIA)
    group(active,{duplicatePickup=true},C.COLLECTIBLE_D1)
    group(cards,{duplicatePickup=true},K.RUNE_JERA)
    group(active,{recycle=true},C.COLLECTIBLE_D20,C.COLLECTIBLE_COMPOST)
    group(cards,{recycle=true},K.CARD_DICE_SHARD)
    group(active,{reroll=true,mayDelete=true},C.COLLECTIBLE_ETERNAL_D6)
    group(cards,{reroll=true},K.RUNE_PERTHRO)
    group(cards,{mantle=true},K.CARD_HOLY)
    group(cards,{dropBone=true},K.CARD_REVERSE_HIEROPHANT)
    group(cards,{slow=true,boost=true},K.CARD_REVERSE_STRENGTH)
    group(cards,{shield=true,contact=true},K.CARD_SOUL_JUDAS)
    group(cards,{flight=true},K.CARD_HANGED_MAN)
    group(pills,{shield=true,contact=true},P.PILLEFFECT_POWER)
    group(pills,{upgrade="puberty"},P.PILLEFFECT_PUBERTY)
    local support={summon=true,roomOnly=true}
    group(active,support,C.COLLECTIBLE_GELLO,C.COLLECTIBLE_DELIRIOUS,C.COLLECTIBLE_PLUM_FLUTE,
        C.COLLECTIBLE_SCOOPER,C.COLLECTIBLE_SCISSORS)
    group(active,{army=true},C.COLLECTIBLE_FRIEND_FINDER,C.COLLECTIBLE_JAR_OF_WISPS,
        C.COLLECTIBLE_LEMEGETON)
    group(cards,{army=true},K.CARD_SOUL_LILITH)
    group(active,{afterKills=true},C.COLLECTIBLE_BOOK_OF_THE_DEAD,C.COLLECTIBLE_JAR_OF_FLIES)
    group(active,{burst=true},C.COLLECTIBLE_SHARP_STRAW)
    group(active,{split=true},C.COLLECTIBLE_TEAR_DETONATOR)
    group(active,{proc=true},C.COLLECTIBLE_DULL_RAZOR)
    group(active,{jump=true},C.COLLECTIBLE_HOW_TO_JUMP)
    group(active,{melee=true},C.COLLECTIBLE_BERSERK)
    group(cards,{melee=true},K.CARD_SOUL_SAMSON)
    group(cards,{leech=true},K.CARD_SOUL_MAGDALENE)
    group(active,{burst=true,aligned=true},C.COLLECTIBLE_HEAD_OF_KRAMPUS)
    group(active,{burst=true,radial=true},C.COLLECTIBLE_TAMMYS_HEAD,C.COLLECTIBLE_ISAACS_TEARS)
    group(active,{burst=true,aimed=true},C.COLLECTIBLE_SHOOP_DA_WHOOP,C.COLLECTIBLE_CANDLE,
        C.COLLECTIBLE_RED_CANDLE,C.COLLECTIBLE_BOOMERANG,C.COLLECTIBLE_FRIEND_BALL,
        C.COLLECTIBLE_BLACK_HOLE,C.COLLECTIBLE_DECAP_ATTACK)
    group(active,{blast=true,nearby=true},C.COLLECTIBLE_WAIT_WHAT)
    group(active,{giant=true},C.COLLECTIBLE_MEGA_MUSH)
    group(active,{partial=true,shout=true},C.COLLECTIBLE_LARYNX)
    group(active,{beam=true},C.COLLECTIBLE_SULFUR,C.COLLECTIBLE_MEGA_BLAST)
    group(cards,{beam=true},K.CARD_SOUL_AZAZEL)
    group(active,{coins=1},C.COLLECTIBLE_MAGIC_FINGERS)
    group(active,{coins=5},C.COLLECTIBLE_GOLDEN_RAZOR)
    group(active,{eliminate=true},C.COLLECTIBLE_ABYSS)
    group(active,{flip=true},C.COLLECTIBLE_FLIP)
    bind(active,"item")
    bind(cards,"card")
    bind(pills,"pill")
end

function Activation.geometry(ctx,p,enemy)
    local dx,dy=enemy.x-p.x,enemy.y-p.y
    local d=math.sqrt(dx*dx+dy*dy)-enemy.size
    ctx.nearest=min(ctx.nearest,d)
    if d<=90 then ctx.nearby=ctx.nearby+1 end
    if min(abs(dx),abs(dy))<=enemy.size+6 then
        ctx.aligned=true
        if d<215 and p.player.GetFireDirection then
            local dir=p.player:GetFireDirection()
            local axis=abs(dx)>abs(dy) and (dx>0 and Direction.RIGHT or Direction.LEFT)
                or (dy>0 and Direction.DOWN or Direction.UP)
            if dir==axis then ctx.aimed=true end
        end
    end
end

-- Partial use is meaningful only for effects that explicitly permit it.
function Activation.ready(player,slot,effect)
    if not player:NeedsCharge(slot) then return true end
    return effect and effect.partial and player.GetActiveCharge and player:GetActiveCharge(slot)>0
end

-- Smelted trinkets still change the result of pressing the active button.
function Activation.reliable(player)
    local T=TrinketType
    return not (player:HasTrinket(T.TRINKET_BROKEN_REMOTE) or player:HasTrinket(T.TRINKET_BUTTER)
        or player:HasTrinket(T.TRINKET_M) or player:HasTrinket(T.TRINKET_EXPANSION_PACK))
end

function Activation.allowed(effect,ctx)
    if effect.aimed and not ctx.aimed then return false end
    if effect.aligned and not ctx.aligned then return false end
    if effect.radial and not ctx.aligned and ctx.nearby<2 then return false end
    if effect.nearby and ctx.nearby==0 then return false end
    if effect.roomOnly and not (ctx.hard or ctx.danger) then return false end
    if effect.mayDelete and not ctx.expendable then return false end
    if effect.changesDrops and ctx.loose then return false end
    if effect.changesBoss and not ctx.boss and not ctx.critical and not ctx.bossDone then return false end
    if effect.changesReward and not (ctx.rewardTaken or ctx.bossDone) then return false end
    return true
end

function Activation.score(e,ctx,add)
    -- Don't summon a stomp in an empty room or while touching a target.
    if e.singleTarget and ctx.targets>0 and ctx.nearest>65 and (ctx.hard or ctx.total>=35) then
        add(60,"stomp")
    end
    if e.convertRed and ctx.critical and ctx.redUser and ctx.canSoul and ctx.missing>=2
        and not ctx.fragile and not ctx.freeHeal and ctx.red+ctx.missing>=4 then
        add(130,"convert health")
    end
    if e.mantle and not ctx.mantle then add(100,"mantle") end
    if e.jump and ctx.danger and ctx.grounded then add(72,"jump") end
    if e.proc and ctx.bloodBonus and ctx.hard then add(36,"proc") end
    if e.split and ctx.hard and ctx.tears>=3 then add(50,"split") end
    if e.melee and ctx.danger and ctx.nearby>=2 then add(85,"melee") end
    if e.leech and ctx.redUser and ctx.missing>=2 and ctx.nearby>=2 then add(65,"leech") end
    if e.projectileGuard and ctx.bullets>=3 then add(ctx.danger and 160 or 68,"repel") end
    if e.push and (ctx.nearest<48 or ctx.danger) then add(72,"push") end
    if e.blast and ctx.nearby>0 then add(15+10*ctx.nearby,"area") end
    if e.shout and ctx.charges>=1 and ctx.nearest<55+ctx.charges*10
        and (ctx.danger or ctx.charges>=6) then add(45,"area") end
    if e.swarm and not ctx.boss and ctx.targets>=4 then add(65,"clear") end
    if e.coins and ctx.hard and ctx.coins>=ctx.coinReserve+e.coins then
        add(e.coins==1 and min(65,ctx.targets*12) or 42,"spend")
    end
    if e.giant and (ctx.hard or ctx.danger) then add(ctx.danger and 205 or 85,"giant") end
    if e.beam and ctx.hard and ctx.aligned and (ctx.boss or ctx.targets>=5) then add(77,"beam") end
    if e.army and (ctx.clear or ctx.hard) then add(35,"army") end
    if e.afterKills and ctx.kills>=3 and (ctx.clear or ctx.hard) then add(28,"reinforce") end
    if not ctx.clear then return end
    if e.slot and ctx.exploring and not ctx.collect and ctx.coins>=ctx.coinReserve+15 then
        add(8,"surplus")
    end
    if e.gift and ctx.exploring and not ctx.blind and not ctx.collect then add(80,"angel gift") end
    if e.eternal and ctx.redUser and not ctx.eternal and ctx.bossDone then add(35,"eternal") end
    if e.rotten and ctx.redUser and ctx.missing>=2 and not ctx.freeHeal then add(27,"rotten") end
    if e.jar then
        local n=ctx.charges
        if (n==3 and ctx.needBomb) or (n==4 and ctx.needKey) or (n==5 and ctx.critical and ctx.missing>=2)
            or (n==8 and ctx.canSoul) or n==10 or n==11 then add(50,"supply jar") end
    end
    if e.timedGate and ctx.timedGate then add(140,"open gate") end
    if e.store and ctx.coins>=30 and ctx.exploring then add(24,"stock") end
    if e.heartJar and ctx.jarHearts>0 and ctx.missing>0 and not ctx.freeHeal then add(45,"release hearts") end
    if e.dropBone and ctx.canBone then add(30,"bone") end
    if e.smelt and ctx.smelt then add(46,"smelt") end
    if e.swapResources and ctx.swap then add(42,"swap") end
    if e.recycle and ctx.recycle then add(36,"recycle") end
    if e.reveal and not e.red and ctx.exploring and not ctx.revealed then add(25,"map") end
    if e.spawnItem and ctx.premium and not ctx.blind then add(65,"generate") end
    if e.coupon and ctx.stock>0 and (not e.singleUse or ctx.stock>=2 or ctx.critical) then add(68,"coupon") end
    if e.duplicateItems and ctx.duplicateItems then add(75,"duplicate items") end
    if e.duplicatePickup and ctx.duplicatePickup then add(45,"duplicate pickup") end
    if e.eliminate and ctx.reroll and ctx.expendable then add(53,"absorb") end
    if e.flip and ctx.justCollected and not ctx.blind and not ctx.fragile then add(55,"flip") end
end

return Activation
