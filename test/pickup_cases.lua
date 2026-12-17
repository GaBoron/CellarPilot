return function(setup,pickup,step,move,room,status)
    local C,V,T=CollectibleType,PickupVariant,TrinketType
    local kind,configs=RoomType.ROOM_TREASURE,{}
    function room:GetType() return kind end
    function Isaac.GetItemConfig()
        return {GetCollectible=function(_,id) return configs[id] end}
    end
    local function config(id,quality,active)
        configs[id]={Quality=quality,Type=active and ItemType.ITEM_ACTIVE or ItemType.ITEM_PASSIVE,
            HasTags=function() return false end}
        return configs[id]
    end
    local function offer(id,x,trinket)
        local item=pickup(trinket and V.PICKUP_TRINKET or V.PICKUP_COLLECTIBLE,x or 320,160,id)
        item.SubType,item.OptionsPickupIndex=id,0
        return item
    end
    local function begin(label)
        step(Keyboard.KEY_F8)
        assert(status():find(label,1,true),label.." expected, got "..status())
    end
    local function first(p,items,label,expected)
        begin(label)
        for i=1,180 do
            move(p.Size)
            for _,item in ipairs(items) do
                if (item.Position.X-p.Position.X)^2+(item.Position.Y-p.Position.Y)^2<20^2 then
                    assert(item.SubType==expected,"walked into the wrong offer")
                    return
                end
            end
            step()
        end
        error("failed to reach "..expected)
    end

    -- Same relative positions, different ability to exploit an effect.
    config(C.COLLECTIBLE_SPOON_BENDER,3)
    config(C.COLLECTIBLE_BELT,2)
    local choices={offer(C.COLLECTIBLE_SPOON_BENDER,240),offer(C.COLLECTIBLE_BELT,400)}
    for _,item in ipairs(choices) do item.OptionsPickupIndex=1 end
    local p=setup(choices)
    first(p,choices,"Passive",C.COLLECTIBLE_SPOON_BENDER)
    p=setup(choices)
    function p:HasCollectible(id) return id==C.COLLECTIBLE_SACRED_HEART end
    p.MoveSpeed=0.8
    first(p,choices,"Passive",C.COLLECTIBLE_BELT)

    config(C.COLLECTIBLE_D6,4,true)
    config(C.COLLECTIBLE_HOURGLASS,1,true)
    local items={offer(C.COLLECTIBLE_D6)}
    p=setup(items)
    p.active=C.COLLECTIBLE_HOURGLASS
    first(p,items,"Upgrade active",C.COLLECTIBLE_D6)
    p.active=C.COLLECTIBLE_D6
    items[1]=offer(C.COLLECTIBLE_HOURGLASS)
    step()
    assert(status():find("Manual travel"),"reclaimed the dropped active")
    p=setup({offer(C.COLLECTIBLE_D6)})
    p.active=C.COLLECTIBLE_HOURGLASS
    function p:HasCollectible(id) return id==C.COLLECTIBLE_SCHOOLBAG end
    begin("Manual travel")

    -- This stat upgrade has no entry in the hand-authored passive table.
    -- Keep it for a slow shooter and reroll it when fire rate is good.
    config(C.COLLECTIBLE_WIRE_COAT_HANGER,1)
    for _,delay in ipairs({16,6}) do
        p=setup({offer(C.COLLECTIBLE_WIRE_COAT_HANGER)})
        p.active,p.charged,p.MaxFireDelay=C.COLLECTIBLE_D6,true,delay
        begin(delay==16 and "Passive" or "Use")
    end

    -- A nominally high-quality item can still be unsafe to purchase.
    kind=RoomType.ROOM_SHOP
    config(C.COLLECTIBLE_IPECAC,4)
    local stock=offer(C.COLLECTIBLE_IPECAC)
    stock.Price=15
    p=setup({stock})
    function p:GetNumCoins() return 20 end
    begin("Manual travel")
    function p:HasCollectible(id) return id==C.COLLECTIBLE_HOST_HAT end
    step()
    assert(status():find("Buy item"))

    -- An unwanted active and a neutral mid-tier item can both be rerolled
    -- even if they share a choice, but never sacrifice the good option.
    kind=RoomType.ROOM_TREASURE
    config(C.COLLECTIBLE_BELT,2)
    config(C.COLLECTIBLE_HOURGLASS,2,true)
    local pair={offer(C.COLLECTIBLE_BELT,240),offer(C.COLLECTIBLE_HOURGLASS,400)}
    for _,choice in ipairs(pair) do choice.OptionsPickupIndex=3 end
    p=setup(pair)
    p.active,p.charged=C.COLLECTIBLE_D6,true
    begin("Use")
    p=setup(pair)
    p.active,p.charged,p.MoveSpeed=C.COLLECTIBLE_D6,true,0.75
    begin("Passive")
    local high=offer(C.COLLECTIBLE_SPOON_BENDER)
    kind=RoomType.ROOM_DEVIL
    high.Price=PickupPrice.PRICE_TWO_HEARTS
    p=setup({high})
    p.health=10
    function p:GetMaxHearts() return 10 end
    begin("Deal")
    function high:IsBlind() return true end
    step()
    assert(status():find("Manual travel"),"paid for a hidden deal")
    high.IsBlind=nil
    p.health=6
    step()
    assert(status():find("Manual travel"),"unsafe early devil trade")
    high.Price=PickupPrice.PRICE_THREE_SOULHEARTS
    p=setup({high})
    function p:GetSoulHearts() return 6 end
    begin("Deal")
    for _=1,3 do step(Keyboard.KEY_F9) end
    assert(not status():find("Deal"),"Mega route spent health")
    for _=1,8 do step(Keyboard.KEY_F9) end

    -- A single key normally belongs to the next treasure door. Late in
    -- a normal run, a closed chest can be the best use of that key.
    local old=pickup(V.PICKUP_OLDCHEST,240,160,88)
    local level=Game():GetLevel()
    local getStage=level.GetStage
    kind=RoomType.ROOM_DEFAULT
    p=setup({old})
    function p:GetNumKeys() return 1 end
    begin("Manual travel")
    function level:GetStage() return LevelStage.STAGE4_2 end
    step()
    assert(status():find("Last key"))
    old.SubType=ChestSubType.CHEST_OPENED
    step()
    assert(status():find("Manual travel"),"pursued an opened chest")
    level.GetStage=getStage
    local haunted=pickup(V.PICKUP_HAUNTEDCHEST,240,160,89)
    p=setup({haunted})
    p.health=1
    begin("Manual travel")
    p.health=8
    step()
    assert(status():find("Haunted chest"))
    haunted.Variant=V.PICKUP_REDCHEST
    step()
    assert(status():find("Red chest"))

    kind=RoomType.ROOM_DEFAULT
    p=setup({offer(T.TRINKET_CURVED_HORN,nil,true)})
    p.trinket=T.TRINKET_TICK
    begin("Manual travel")
    p.trinket=0
    step()
    assert(status():find("Trinket"))
    p=setup({offer(T.TRINKET_PANIC_BUTTON,nil,true)})
    begin("Manual travel")
    items={offer(T.TRINKET_SIGIL_OF_BAPHOMET,nil,true)}
    p=setup(items)
    first(p,items,"Trinket",T.TRINKET_SIGIL_OF_BAPHOMET)
    p=setup({offer(T.TRINKET_STRANGE_KEY,nil,true)})
    p.trinket=T.TRINKET_CANCER
    for i=1,5 do step(Keyboard.KEY_F9) end
    begin("Upgrade trinket")
    return {synergy="pass",replacement="pass",purchase="pass",deals="pass",chests="pass",
        trinketGuard="pass",reroll="pass"}
end
