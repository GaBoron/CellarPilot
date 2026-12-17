-- All decisions go through the registered post-update and input callbacks.
return function(setup,entity,pickup,step,input,move,room,game)
    local C,K,A=CollectibleType,Card,ButtonAction
    local item,consumable=A.ACTION_ITEM,A.ACTION_PILLCARD
    local function action()
        local use=input(item,nil,InputHook.IS_ACTION_TRIGGERED)
        local pocket=input(consumable,nil,InputHook.IS_ACTION_TRIGGERED)
        assert(not (use and pocket))
        return use and item or (pocket and consumable or nil)
    end
    local function start(expected)
        step(Keyboard.KEY_F8)
        assert(action()==expected,"unexpected first action "..tostring(action()))
        if expected then
            assert(input(expected)==1 and input(expected,nil,InputHook.IS_ACTION_PRESSED))
            assert(input(expected,{})==nil)
        end
    end
    local function foe(x,y,kind)
        local e=entity(kind or 10,x,y,15)
        e.HitPoints=40
        function e:IsActiveEnemy() return true end
        return e
    end
    local group={}
    for i=1,8 do
        local a=i*math.pi/4
        group[i]=foe(80+41*math.cos(a),160+41*math.sin(a))
    end
    local p=setup(false,group)
    p.active,p.charged,p.card,p.health=C.COLLECTIBLE_BOOK_OF_SHADOWS,true,K.CARD_CHARIOT,1
    start(nil)
    local uses=0
    for i=1,52 do
        step()
        if action() then
            assert(action()==item,"spent a card despite charged shield")
            uses=uses+1
            p.shield,p.charged=true,false
        end
        move(p.Size)
        if not p.shield then
            for _,e in ipairs(group) do
                assert((p.Position.X-e.Position.X)^2+(p.Position.Y-e.Position.Y)^2>=25^2)
            end
        end
    end
    assert(uses==1 and (p.Position.X-80)^2+(p.Position.Y-160)^2>85^2,"shield escape failed")

    local dash=foe(130,160)
    dash.boss,dash.Velocity.X=true,-18
    p=setup(false,{dash})
    p.active,p.charged,p.card=C.COLLECTIBLE_BOOK_OF_SHADOWS,true,K.RUNE_ALGIZ
    start(item)
    dash.Velocity.X=18
    p=setup(false,{dash})
    p.card=K.RUNE_ALGIZ
    start(nil)
    local shot=entity(EntityType.ENTITY_PROJECTILE,114,160,5)
    shot.Velocity.X=-17
    p=setup(false,{shot})
    p.card=K.RUNE_ALGIZ
    start(consumable)
    shot.ProjectileFlags=ProjectileFlags.CANT_HIT_PLAYER
    p=setup(false,{shot})
    p.card=K.RUNE_ALGIZ
    start(nil)
    -- A lobbed shot still threatens the player after the doors open.
    shot.ProjectileFlags=ProjectileFlags.EXPLODE
    shot.Position.X,shot.Velocity.X=120,0
    shot.Height,shot.FallingSpeed,shot.FallingAccel=-8,2,0
    p=setup(true,{shot})
    p.active,p.charged,p.card=C.COLLECTIBLE_BOOK_OF_SHADOWS,true,K.CARD_CHARIOT
    start(item)
    p=setup(true,{shot})
    p.card,p.safeUntil=K.RUNE_ALGIZ,30
    start(nil)
    p=setup(true,{shot})
    p.active,p.charged=C.COLLECTIBLE_WOODEN_NICKEL,true
    start(nil)
    p=setup(true,{shot})
    p.card=K.RUNE_ALGIZ
    function p:HasCollectible(id) return id==C.COLLECTIBLE_HOST_HAT end
    start(nil)

    local boss=foe(380,160)
    boss.boss=true
    p=setup(true)
    p.active,p.charged=C.COLLECTIBLE_MONSTROS_TOOTH,true
    start(nil)
    p=setup(false,{boss})
    p.active,p.charged=C.COLLECTIBLE_MONSTROS_TOOTH,true
    start(item)
    p=setup(true)
    p.active,p.charged,p.health=C.COLLECTIBLE_GUPPYS_PAW,true,2
    start(item)
    p=setup(true)
    p.active,p.charged,p.health=C.COLLECTIBLE_GUPPYS_PAW,true,4
    start(nil)
    p=setup(false,{boss})
    p.active,p.charged=C.COLLECTIBLE_BOX_OF_FRIENDS,true
    start(nil)
    p=setup(false,{boss})
    function p:GetPlayerType() return PlayerType.PLAYER_LILITH end
    p.active,p.charged=C.COLLECTIBLE_BOX_OF_FRIENDS,true
    start(item)
    p=setup(true)
    function p:GetPlayerType() return PlayerType.PLAYER_KEEPER end
    p.active,p.charged,p.health=C.COLLECTIBLE_WOODEN_NICKEL,true,2
    start(item)
    p=setup(true)
    function p:GetPlayerType() return PlayerType.PLAYER_EVE end
    function p:GetSoulHearts() return 4 end
    p.active,p.charged,p.health=C.COLLECTIBLE_YUM_HEART,true,2
    start(nil)
    p=setup(false,{boss})
    p.active,p.charged=C.COLLECTIBLE_BOOK_OF_BELIAL,true
    start(item)
    step()
    assert(input(item)==nil,"held active input")
    p=setup(false,{boss})
    p.active,p.charged=C.COLLECTIBLE_BOOK_OF_BELIAL,false
    start(nil)
    p=setup(false,{foe(320,160)})
    p.active,p.charged=C.COLLECTIBLE_BOOK_OF_BELIAL,true
    start(nil)

    -- Generated profiles must reach input, respect range and use the
    -- shot axis already lined up by the combat planner.
    p=setup(false,{boss})
    p.active,p.charged=C.COLLECTIBLE_BEAN,true
    start(nil)
    local near=foe(145,160)
    near.boss=true
    p=setup(false,{near})
    p.active,p.charged=C.COLLECTIBLE_BEAN,true
    start(item)
    p=setup(false,{near})
    p.active,p.charged=C.COLLECTIBLE_SHOOP_DA_WHOOP,true
    function p:GetFireDirection() return self.direction end
    p.direction=Direction.DOWN
    start(nil)
    p.direction=Direction.RIGHT
    step()
    assert(action()==item,"missed lined-up active")
    p=setup(false,{near})
    p.active,p.charged=C.COLLECTIBLE_MAGIC_FINGERS,true
    function p:GetNumCoins() return self.cash end
    p.cash=15
    start(nil)
    p.cash=16
    step()
    assert(action()==item,"ignored surplus coin")
    for _=1,75 do step() assert(not action(),"repeated paid input") end

    -- A request can be ignored by the engine. Retry only after actual
    -- replenishment. Partial-charge items must match their intended tier.
    p=setup(true)
    p.active,p.charged=C.COLLECTIBLE_MOMS_BOTTLE_OF_PILLS,true
    start(item)
    for _=1,100 do step() assert(not action(),"stuck requesting supplies") end
    p.charged=false
    step()
    p.charged=true
    step()
    assert(action()==item,"failed to rearm after charge cycle")
    p=setup(true)
    p.active,p.energy=C.COLLECTIBLE_EVERYTHING_JAR,2
    function p:GetActiveCharge() return self.energy end
    start(nil)
    p.energy=4
    step()
    assert(action()==item,"missing key tier")
    p.energy=12
    assert(not action(),"spent unintended jar tier")
    p=setup(false,{near})
    p.active,p.energy=C.COLLECTIBLE_LARYNX,1
    function p:GetActiveCharge() return self.energy end
    start(nil)
    p.energy=6
    step()
    assert(action()==item,"missed shout threshold")
    p=setup(true)
    p.active,p.charged,p.trinket=C.COLLECTIBLE_SMELTER,true,TrinketType.TRINKET_STRANGE_KEY
    start(nil)
    p.trinket=TrinketType.TRINKET_CURVED_HORN
    step()
    assert(action()==item,"did not smelt permanent bonus")
    p=setup(true)
    p.active,p.charged=C.COLLECTIBLE_R_KEY,true
    start(nil)
    p=setup(false,{boss})
    p.active,p.charged=C.COLLECTIBLE_PLAN_C,true
    start(nil)
    p=setup(false,{boss})
    p.active,p.charged,p.card=C.COLLECTIBLE_BOOK_OF_BELIAL,true,K.CARD_DEVIL
    function p:HasTrinket(id) return id==TrinketType.TRINKET_BROKEN_REMOTE end
    start(consumable)

    -- Same inventory, different effective damage. Spider Butt clears the
    -- weak wave. Against tougher targets Death actually removes the pack.
    local wave={foe(320,120),foe(360,160),foe(400,200)}
    for _,e in ipairs(wave) do e.HitPoints=9 end
    p=setup(false,wave)
    p.active,p.charged,p.card=C.COLLECTIBLE_SPIDER_BUTT,true,K.CARD_DEATH
    start(item)
    for _,e in ipairs(wave) do e.HitPoints=35 end
    p=setup(false,wave)
    p.active,p.charged,p.card=C.COLLECTIBLE_SPIDER_BUTT,true,K.CARD_DEATH
    start(consumable)
    p=setup(false,wave)
    p.active,p.charged,p.card=C.COLLECTIBLE_NECRONOMICON,true,K.CARD_SUN
    start(item)
    p=setup(false,wave)
    p.active,p.charged,p.card,p.health=C.COLLECTIBLE_NECRONOMICON,true,K.CARD_SUN,2
    start(consumable)
    p=setup(false,wave)
    p.active,p.charged,p.card,p.Damage=C.COLLECTIBLE_NECRONOMICON,true,K.CARD_SUN,100
    start(nil)
    p=setup(false,{boss})
    p.card=K.CARD_MAGICIAN
    function p:HasCollectible(id) return id==C.COLLECTIBLE_SPOON_BENDER end
    start(nil)
    p=setup(false,{boss})
    p.card=K.CARD_MAGICIAN
    start(consumable)
    p=setup(false,{boss})
    p.card=K.CARD_DEVIL
    start(consumable)

    p=setup(false,{foe(310,160,EntityType.ENTITY_MOM)})
    p.active,p.charged=C.COLLECTIBLE_BIBLE,true
    start(item)
    p=setup(false,{foe(310,160,EntityType.ENTITY_SATAN)})
    p.active,p.charged=C.COLLECTIBLE_BIBLE,true
    start(nil)

    p=setup(true,{pickup(PickupVariant.PICKUP_HEART,200,160,1)})
    p.active,p.charged,p.health=C.COLLECTIBLE_YUM_HEART,true,2
    function p:CanPickRedHearts() return true end
    start(nil)
    p=setup(false,{boss})
    p.pocket,p.pocketCharged,p.health=C.COLLECTIBLE_YUM_HEART,true,2
    start(consumable)
    p=setup(false,{boss})
    p.card,p.health=K.CARD_SUN,2
    start(consumable)
    p.card=K.CARD_SUICIDE_KING
    assert(action()==nil,"pocket changed before input")

    local pool={}
    function game:GetItemPool() return pool end
    function pool:IsPillIdentified() return self.known end
    function pool:GetPillEffect()
        assert(self.known,"peeked at unidentified pill")
        return self.effect
    end
    p=setup(true)
    p.pill=PillColor.PILL_BLUE_BLUE
    start(nil)
    p=setup(true)
    p.pill=PillColor.PILL_BLUE_BLUE
    function p:GetSoulHearts() return 2 end
    start(consumable)
    step()
    assert(action()==nil)
    p=setup(true)
    p.pill=PillColor.PILL_BLUE_BLUE
    function p:HasCollectible(id) return id==C.COLLECTIBLE_LUCKY_FOOT end
    start(consumable)
    p=setup(true)
    p.pill=PillColor.PILL_BLUE_BLUE
    function p:GetSoulHearts() return 4 end
    function p:HasCollectible(id) return id==C.COLLECTIBLE_FALSE_PHD end
    start(nil)
    p=setup(false,{boss})
    p.pill=PillColor.PILL_BLUE_BLUE
    function p:GetSoulHearts() return 4 end
    start(nil)
    p=setup(true)
    p.pill=PillColor.PILL_BLUE_BLUE
    start(nil)
    pool.known,pool.effect=true,PillEffect.PILLEFFECT_HEALTH_DOWN
    step()
    assert(action()==nil)
    pool.effect=PillEffect.PILLEFFECT_TEARS_UP
    step()
    assert(action()==consumable)
    p=setup(true)
    p.active,p.charged,p.pill=C.COLLECTIBLE_PLACEBO,true,PillColor.PILL_BLUE_BLUE
    start(item)
    p=setup(true)
    p.card=K.CARD_SPADES_2
    start(consumable)
    p=setup(true)
    p.card=K.CARD_SPADES_2
    function p:HasCollectible(id) return id==C.COLLECTIBLE_ECHO_CHAMBER end
    start(nil)
    p.active,p.charged=C.COLLECTIBLE_BLANK_CARD,true
    step()
    assert(action()==item)
    p.card=K.CARD_TOWER
    assert(action()==nil,"copied a different card")
    p=setup(true)
    p.active,p.charged,p.card=C.COLLECTIBLE_BLANK_CARD,true,K.CARD_SOUL_LILITH
    start(consumable)
    p=setup(true)
    p.active,p.charged,p.card=C.COLLECTIBLE_CLEAR_RUNE,true,K.CARD_SOUL_LILITH
    start(item)
    p=setup(true)
    p.pill,p.active,p.charged=PillColor.PILL_BLUE_BLUE,C.COLLECTIBLE_PLACEBO,true
    pool.effect=PillEffect.PILLEFFECT_BOMBS_ARE_KEYS
    start(nil)
    function p:GetNumBombs() return 5 end
    step()
    assert(action()==item,"did not trade surplus bombs for keys")

    local quality=1
    function Isaac.GetItemConfig()
        return {GetCollectible=function()
            return {Type=ItemType.ITEM_PASSIVE,Quality=quality,HasTags=function() return false end}
        end}
    end
    function room:GetType() return RoomType.ROOM_TREASURE end
    local pedestal=pickup(PickupVariant.PICKUP_COLLECTIBLE,320,160,6)
    pedestal.OptionsPickupIndex=0
    p=setup(true,{pedestal})
    p.active,p.charged=C.COLLECTIBLE_D6,true
    start(item)
    p=setup(true,{pedestal})
    p.card=K.RUNE_PERTHRO
    start(consumable)
    p=setup(true)
    p.active,p.charged=C.COLLECTIBLE_MYSTERY_GIFT,true
    start(nil)
    function room:GetType() return RoomType.ROOM_SECRET end
    step()
    assert(action()==item,"missed item pool opportunity")
    function room:GetType() return RoomType.ROOM_TREASURE end
    local battery=pickup(PickupVariant.PICKUP_LIL_BATTERY,440,160,8)
    local loot={pedestal,battery}
    p=setup(true,loot)
    p.active,p.charged=C.COLLECTIBLE_D6,false
    start(nil)
    for _=1,150 do
        move(p.Size)
        local x,y=p.Position.X,p.Position.Y
        assert((x-320)^2+(y-160)^2>=20^2,"collected pedestal before recharge")
        if (x-440)^2+(y-160)^2<20^2 then
            p.charged=true
            table.remove(loot)
            break
        end
        step()
    end
    step()
    assert(p.charged and action()==item,"did not recharge then reroll")
    pedestal.SubType=C.COLLECTIBLE_BREAKFAST
    p=setup(true,{pedestal})
    p.active,p.charged,p.health=C.COLLECTIBLE_D6,true,1
    start(nil)
    pedestal.SubType=1
    p=setup(true,{pedestal,pickup(PickupVariant.PICKUP_COLLECTIBLE,200,160,7)})
    p.active,p.charged=C.COLLECTIBLE_D6,true
    start(nil)
    quality=4
    p=setup(true,{pedestal})
    p.active,p.charged=C.COLLECTIBLE_D6,true
    start(nil)
    function room:GetType() return RoomType.ROOM_SHOP end
    quality,pedestal.Price=1,15
    p=setup(true,{pedestal})
    p.active,p.charged=C.COLLECTIBLE_D6,true
    start(nil)
    function p:GetNumCoins() return 15 end
    step()
    assert(action()==item,"ignored affordable weak shop pedestal")
    function room:GetType() return RoomType.ROOM_ANGEL end
    quality,pedestal.Price=2,0
    p=setup(true,{pedestal})
    p.active,p.charged=C.COLLECTIBLE_D6,true
    start(item)
    quality=3
    p=setup(true,{pedestal})
    p.active,p.charged=C.COLLECTIBLE_D6,true
    start(nil)
    function room:GetType() return RoomType.ROOM_CURSE end
    quality=1
    pedestal.SubType=C.COLLECTIBLE_BLOOD_OATH
    p=setup(true,{pedestal})
    p.active,p.charged=C.COLLECTIBLE_D6,true
    start(item)
    function room:GetType() return RoomType.ROOM_DEVIL end
    pedestal.Price=PickupPrice.PRICE_ONE_HEART
    p=setup(true,{pedestal})
    p.active,p.charged=C.COLLECTIBLE_D6,true
    start(nil)
    p.health=10
    function p:GetMaxHearts() return 10 end
    step()
    assert(action()==item,"passed an affordable weak deal")
    function room:GetType() return RoomType.ROOM_TREASURE end
    pedestal.Price=0
    pedestal.SubType=C.COLLECTIBLE_KNIFE_PIECE_1
    p=setup(true,{pedestal})
    p.active,p.charged=C.COLLECTIBLE_D6,true
    start(nil)
    pedestal.SubType=C.COLLECTIBLE_BLOOD_OATH
    function pedestal:IsBlind() return true end
    p=setup(true,{pedestal})
    p.active,p.charged=C.COLLECTIBLE_D6,true
    start(nil)
    pedestal.IsBlind=nil
    -- The Battery can accept additional charge even when the first bar
    -- is ready. Don't spend the same bar twice or collect before retry.
    local charge,reserve=6,6
    p=setup(true,{pedestal})
    p.active,p.charged=C.COLLECTIBLE_D6,false
    function p:GetActiveCharge() return charge end
    function p:GetBatteryCharge() return reserve end
    function p:HasCollectible(id) return id==C.COLLECTIBLE_BATTERY end
    function Isaac.GetItemConfig()
        return {GetCollectible=function(_,id)
            if id==C.COLLECTIBLE_D6 then return {Type=ItemType.ITEM_ACTIVE,MaxCharges=6,Quality=4} end
            return {Type=ItemType.ITEM_PASSIVE,Quality=1,HasTags=function() return false end}
        end}
    end
    start(item)
    reserve=0
    local repeats=0
    for _=1,20 do
        step()
        if action() then repeats=repeats+1 end
    end
    assert(repeats==1,"failed to spend the second bar exactly once")
    charge=5
    step()
    assert(not action())
    p=setup(true)
    p.card=K.CARD_JUSTICE
    step(Keyboard.KEY_F6)
    start(nil)
    step(Keyboard.KEY_F6)
    assert(action()==consumable)
    return {shield="pass",impacts="pass",combat="pass",healing="pass",pills="pass",copy="pass",
        reroll="pass",effects="pass",generated="pass",timing="pass",rearm="pass"}
end
