-- Optional engine-only audit. Evaluate synthetic offers against the live
-- player's abilities and ItemConfig without spawning or granting anything.
local Catalog=include("catalog")
local Strategy=include("strategy")
local Valuation=include("valuation")
local Effects=include("effects")
local Character=include("character")
local Routes=include("routes")
return function(player,route)
    local config=Isaac.GetItemConfig()
    local level=Game():GetLevel()
    local s=Strategy.inventory(player,level,Character.read(player))
    Routes.plan(s,level,Game():GetRoom(),route,{})
    s.autoUse,s.blind=true,false
    local item={Price=0,OptionsPickupIndex=0,IsShopItem=function() return false end}
    local active,usable,missing=0,0,0
    local function check(kind,variant,count)
        local total,take=0,0
        item.Variant=variant
        for id=1,count-1 do
            if Catalog.read(kind,id).known then
                local cfg
                if kind=="item" then cfg=config:GetCollectible(id) else cfg=config:GetTrinket(id) end
                if cfg then
                    item.SubType=id
                    total=total+1
                    if kind=="item" then
                        local value=Valuation.value(id,s,cfg)
                        assert(type(value)=="number" and value==value,"invalid value for "..id)
                        if cfg.Type==ItemType.ITEM_ACTIVE then
                            active=active+1
                            if Effects.active[id] then usable=usable+1 end
                        end
                    end
                    if Strategy.pickup(item,s) then take=take+1 end
                else
                    missing=missing+1
                end
            end
        end
        return kind.." "..take.."/"..total
    end
    local items=check("item",PickupVariant.PICKUP_COLLECTIBLE,CollectibleType.NUM_COLLECTIBLES)
    local trinkets=check("trinket",PickupVariant.PICKUP_TRINKET,TrinketType.NUM_TRINKETS)
    return table.concat({"audit take",items,trinkets,"activeProfiles",usable.."/"..active,"missing",missing}," ")
end
