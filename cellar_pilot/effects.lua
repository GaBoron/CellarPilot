-- Independent effect components. Health uses half hearts. Hit values are
-- damage per vulnerable enemy, not estimates of total room damage.
local Effects = {}
local Activation=include("activation")
local C,K,P = CollectibleType,Card,PillEffect
local guard = {shield=true}
local charge = {shield=true,contact=true}
local belial = {attack=2}
local homing = {homing=true}
local death = {hit=40}
local restore = {red=math.huge}
local slow = {slow=true}
local summon = {summon=true}
local copy = {copy=true}
local generate = {supplies=true}
local familiar = {familiar=true}
local speed = {upgrade="speed"}
local life = {upgrade="health"}
local tears = {upgrade="tears"}
local resist = {resist=true}

Effects.active = {
    [C.COLLECTIBLE_WOODEN_NICKEL]={coin=true},
    [C.COLLECTIBLE_BOX_OF_FRIENDS]={duplicate=true},
    [C.COLLECTIBLE_BOOK_OF_SIN]=generate,
    [C.COLLECTIBLE_DECK_OF_CARDS]=generate,
    [C.COLLECTIBLE_CRYSTAL_BALL]={supplies=true,reveal=true},
    [C.COLLECTIBLE_DARK_ARTS]=charge,
    [C.COLLECTIBLE_THE_NAIL]={attack=0.7,black=1},
    [C.COLLECTIBLE_BOOK_OF_SHADOWS]=guard,
    [C.COLLECTIBLE_MY_LITTLE_UNICORN]=charge,
    [C.COLLECTIBLE_GAMEKID]=charge,
    [C.COLLECTIBLE_YUM_HEART]={red=2},
    [C.COLLECTIBLE_BOOK_OF_BELIAL]=belial,
    [C.COLLECTIBLE_TELEPATHY_BOOK]=homing,
    [C.COLLECTIBLE_PINKING_SHEARS]={summon=true,flight=true},
    [C.COLLECTIBLE_NECRONOMICON]=death,
    [C.COLLECTIBLE_SPIDER_BUTT]={hit=10,slow=true},
    [C.COLLECTIBLE_CRACK_THE_SKY]={burst=true},
    [C.COLLECTIBLE_HOURGLASS]=slow,
    [C.COLLECTIBLE_MOMS_BRA]={freeze=true},
    [C.COLLECTIBLE_GUPPYS_HEAD]=summon,
    [C.COLLECTIBLE_BOX_OF_SPIDERS]=summon,
    [C.COLLECTIBLE_D6]={reroll=true},
    [C.COLLECTIBLE_BIBLE]={execute=true,flight=true},
    [C.COLLECTIBLE_BOOK_OF_REVELATIONS]={soul=2,changesBoss=true},
    [C.COLLECTIBLE_SATANIC_BIBLE]={black=2,changesReward=true},
    [C.COLLECTIBLE_BLANK_CARD]=copy,
    [C.COLLECTIBLE_PLACEBO]=copy,
    [C.COLLECTIBLE_CLEAR_RUNE]=copy
}

Effects.cards = {
    [K.CARD_CHARIOT]=charge, [K.RUNE_ALGIZ]=guard,
    [K.CARD_SUN]={red=math.huge,hit=100,reveal=true},
    [K.CARD_HEARTS_2]={multiply="red"},
    [K.CARD_EMPRESS]={attack=1.5,speed=true}, [K.CARD_DEVIL]=belial,
    [K.CARD_MAGICIAN]=homing, [K.CARD_STRENGTH]={boost=true,tempHeart=true},
    [K.CARD_ERA_WALK]={slow=true,speed=true}, [K.CARD_DEATH]=death,
    [K.RUNE_BERKANO]=summon, [K.RUNE_DAGAZ]={soul=2,cleanse=true},
    [K.CARD_HIEROPHANT]={dropSoul=true}, [K.CARD_JUSTICE]={supplies=true},
    [K.CARD_LOVERS]={dropRed=true}, [K.CARD_SPADES_2]={multiply="keys"},
    [K.CARD_DIAMONDS_2]={multiply="coins"}, [K.CARD_CLUBS_2]={multiply="bombs"}
}

Effects.pills = {
    [P.PILLEFFECT_48HOUR_ENERGY]={recharge=true},
    [P.PILLEFFECT_SEE_FOREVER]={secrets=true},
    [P.PILLEFFECT_SMALLER]={upgrade="smaller"},
    [P.PILLEFFECT_PHEROMONES]={charm=true},
    [P.PILLEFFECT_FRIENDS_TILL_THE_END]=summon,
    [P.PILLEFFECT_INFESTED_QUESTION]=summon,
    [P.PILLEFFECT_FULL_HEALTH]=restore, [P.PILLEFFECT_BALLS_OF_STEEL]={soul=4},
    [P.PILLEFFECT_IM_DROWSY]=slow, [P.PILLEFFECT_PERCS]=resist,
    [P.PILLEFFECT_HEALTH_UP]=life, [P.PILLEFFECT_TEARS_UP]=tears,
    [P.PILLEFFECT_RANGE_UP]={upgrade="range"}, [P.PILLEFFECT_LUCK_UP]={upgrade="luck"},
    [P.PILLEFFECT_SPEED_UP]=speed, [P.PILLEFFECT_PRETTY_FLY]={upgrade="orbital"}
}
Activation.extend(Effects.active,Effects.cards,Effects.pills)

local passive = {
    [C.COLLECTIBLE_INCUBUS]=familiar,[C.COLLECTIBLE_TWISTED_PAIR]=familiar,
    [C.COLLECTIBLE_LITTLE_STEVEN]=familiar,[C.COLLECTIBLE_ROTTEN_BABY]=familiar,
    [C.COLLECTIBLE_MONGO_BABY]=familiar,[C.COLLECTIBLE_FATES_REWARD]=familiar,
    [C.COLLECTIBLE_WAFER]=resist, [C.COLLECTIBLE_SPOON_BENDER]=homing,
    [C.COLLECTIBLE_WOODEN_SPOON]=speed, [C.COLLECTIBLE_BELT]=speed,
    [C.COLLECTIBLE_BREAKFAST]=life, [C.COLLECTIBLE_LUNCH]=life, [C.COLLECTIBLE_DINNER]=life,
    [C.COLLECTIBLE_SAD_ONION]=tears, [C.COLLECTIBLE_TRANSCENDENCE]={flight=true},
    [C.COLLECTIBLE_SACRED_HEART]={homing=true,boost=true},
    [C.COLLECTIBLE_GODHEAD]={homing=true,aura=true}
}

function Effects.hasHoming(player)
    return player:HasCollectible(C.COLLECTIBLE_SPOON_BENDER)
        or player:HasCollectible(C.COLLECTIBLE_SACRED_HEART)
        or player:HasCollectible(C.COLLECTIBLE_GODHEAD)
end

-- Existing capability changes the marginal value of another source. Only
-- discount pure duplicates, never a combined effect such as Sacred Heart.
function Effects.adjustment(effect,player)
    if not effect then return 0 end
    if effect.familiar and (player:GetActiveItem(0)==C.COLLECTIBLE_BOX_OF_FRIENDS
        or player:HasCollectible(C.COLLECTIBLE_BFFS)) then return 2 end
    if effect.upgrade=="speed" then
        if player.MoveSpeed>=2 then return -3 end
        if player.MoveSpeed<0.9 then return 2 end
    end
    if effect.upgrade=="health" and player:GetMaxHearts()>0
        and player:GetHearts()+player:GetSoulHearts()<=2 then return 2 end
    if effect==homing and Effects.hasHoming(player) then return -3 end
    if effect==resist and player:HasCollectible(C.COLLECTIBLE_WAFER) then return -3 end
    if effect.flight and player.CanFly and not (effect.execute or effect.summon) then return -3 end
    return 0
end

-- ItemConfig exposes immediate grants even for items without a hand-written
-- entry. Use the same valuation for a choice, a purchase and a reroll.
function Effects.passiveValue(id,state,config)
    local player,role=state.player,state.role
    local value=Effects.adjustment(passive[id],player)
    if not config then return value end
    local maxRed=config.AddMaxHearts or 0
    local red=math.min(config.AddHearts or 0,math.max(0,role.maxRed+maxRed-role.red))
    local shield=(config.AddSoulHearts or 0)+(config.AddBlackHearts or 0)
    if not role.lost and not role.keeper then
        if role.preserve or role.maxRed==0 then red=0 end
        if role.soulCharge then shield=0 end
        if red+shield>0 then
            value=math.max(value,role.critical and 5 or 1)
        elseif maxRed>0 and role.maxRed>0 then
            value=math.max(value,1)
        end
    end
    if (config.AddKeys or 0)>0 and state.seekKey then value=value+2 end
    if (config.AddBombs or 0)>0 and state.bombs<=state.reserveBombs then value=value+2 end
    if (config.AddCoins or 0)>0 and state.coins<15 then value=value+1 end
    return value
end

local min,max = math.min,math.max

-- Convert marginal benefit into comparable priorities. Survival dominates
-- a hard fight; otherwise avoid spending scarce charges on almost-dead foes.
function Effects.score(effect,ctx,reusable)
    if not Activation.allowed(effect,ctx) then return 0 end
    local score,label=0,nil
    local function add(value,why)
        if value>0 then
            score=score+value
            label=label or why
        end
    end
    if effect.execute and ctx.mom and not ctx.satan then return 500,"execute" end
    Activation.score(effect,ctx,add)
    if effect.coin and (ctx.clear or ctx.coinHeal or ctx.hard) then
        add(ctx.coinHeal and 95 or 18,"coin")
    end
    if effect.duplicate and ctx.familiars and (ctx.hard or ctx.danger) then add(85,"duplicate") end
    if effect.shield and ctx.danger and not ctx.protected then
        add(effect.contact and 220 or 230,"guard")
    end
    local red=effect.red or (effect.multiply=="red" and ctx.red)
    if red and not ctx.freeHeal then
        local gain=min(ctx.missing,red)
        if gain>0 and (ctx.critical or ctx.gateHeal or gain>=min(red,4)) then
            add((ctx.critical and 100 or 15)+gain*6,"heal")
        end
    end
    if (effect.soul and ctx.canSoul) or (effect.black and ctx.canBlack) then
        add((ctx.critical and 100 or 22)+(effect.soul or effect.black)*5,"shield HP")
    end
    if effect.cleanse and ctx.cursed then add(30,"cleanse") end
    if effect.recharge and ctx.needsCharge then add(54,"recharge") end
    if effect.secrets and ctx.exploring then add(55,"secrets") end
    if effect.charm and ctx.targets>=3 and ctx.hard then add(36,"charm") end
    if ctx.targets>0 and (ctx.hard or ctx.danger) then
        local remaining=ctx.total
        if effect.hit then
            local kills=0
            for _,hp in ipairs(ctx.health) do
                remaining=remaining-min(hp,effect.hit)
                if hp<=effect.hit then kills=kills+1 end
            end
            local saved=(ctx.total-remaining)/ctx.damage
            add(min(55,saved*2)+min(60,kills*16),"clear")
        end
        -- A slow applied to a dead enemy contributes nothing.
        if remaining>0 then
            if effect.slow or effect.freeze then add(ctx.danger and 65 or 22,"control") end
            if effect.attack or effect.boost then
                local fraction=effect.boost and 0.3 or effect.attack/(ctx.damage+effect.attack)
                add(min(90,remaining/ctx.damage*fraction*4),"damage")
            end
            if effect.homing and not ctx.homing then add(28,"homing") end
            if effect.tempHeart and ctx.critical then add(65,"buffer") end
            if effect.resist and ctx.fullDamage then add(48,"resist") end
            if effect.burst then add(ctx.boss and 50 or 24,"burst") end
            if effect.speed and ctx.slowPlayer then add(12,"speed") end
            if effect.flight and ctx.grounded and not effect.execute then add(12,"fly") end
        end
    end
    if effect.summon and ctx.targets>0 and (reusable or ctx.hard) then add(24,"summon") end
    if effect.upgrade and (effect.upgrade~="speed" or ctx.speed<2)
        and (effect.upgrade~="shot speed" or ctx.shotSpeed<1.6) then add(30,effect.upgrade) end
    if ctx.clear then
        if effect.reroll and ctx.reroll and (reusable or not ctx.renewableOnly) then add(70,"reroll") end
        if effect.supplies or (effect.dropSoul and ctx.canSoul)
            or (effect.dropRed and ctx.missing>0 and not ctx.freeHeal) then add(25,"supplies") end
        if not ctx.collect and ctx.multiply[effect.multiply] then add(25,"multiply") end
    end
    -- Break ties in favor of rechargeable effects. Preserve a multi-purpose
    -- heal for combined value when another source already clears the room.
    if score>0 and reusable then score=score+10 end
    if effect.reveal and effect.red and ctx.missing==0 and not ctx.danger then score=score-15 end
    return score,label
end

return Effects
