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
    return {synergy="pass",replacement="pass",purchase="pass",trinketGuard="pass",reroll="pass"}
end
