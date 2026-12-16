-- Type IDs read from the local Repentance+ ItemConfig. Normalize quality
-- and inventory to isolate differences in the role and effect rules.
local activeList={
    33,34,35,36,37,38,39,40,41,42,44,45,47,49,56,58,65,
    66,77,78,83,84,85,86,93,97,102,105,107,111,123,124,126,127,
    130,133,135,136,137,145,146,147,158,160,164,166,171,175,177,181,186,
    192,263,282,283,284,285,286,287,288,289,290,291,292,293,294,295,296,
    297,298,323,324,325,326,338,347,348,349,351,352,357,382,383,386,396,
    406,419,421,422,427,434,437,439,441,474,475,476,477,478,479,480,481,
    482,483,484,485,486,487,488,489,490,504,507,510,512,515,516,521,522,
    523,527,536,545,550,552,555,556,557,577,578,580,582,585,604,605,609,
    611,622,623,625,628,631,635,636,638,639,640,642,650,653,655,685,687,
    703,704,705,706,709,710,711,712,713,714,715,719,720,722,723,728,729,
}
local active={}
for _,id in ipairs(activeList) do active[id]=true end
local World=include("world")
local Strategy=include("strategy")
local Routes=include("routes")
local Effects=include("effects")
local Supplies=include("supplies")
local Catalog=include("catalog")
local C=CollectibleType
local V=PickupVariant
return function(id,player,room,level)
    function player:GetPlayerType() return id end
    local cfg={Quality=2,HasTags=function() return false end}
    local config={}
    function config:GetCollectible(n)
        return setmetatable({Type=active[n] and ItemType.ITEM_ACTIVE or ItemType.ITEM_PASSIVE},{__index=cfg})
    end
    function Isaac.GetItemConfig() return config end
    local p=World.player(player)
    local s=Strategy.inventory(player,level,p.role)
    Routes.plan(s,level,room,"Chest",{floor={}})
    s.autoUse,s.blind,s.pedestals=true,false,{}
    local offer={Price=0,OptionsPickupIndex=0,IsShopItem=function() return false end}
    local function evaluate(kind,v,last)
        local offered,accepted=0,0
        offer.Variant=v
        for i=1,last-1 do
            if Catalog.read(kind,i).known then
                offer.SubType=i
                offered=offered+1
                local rank=Strategy.pickup(offer,s)
                if rank then
                    assert(rank==rank and math.abs(rank)<1000,"bad rank")
                    accepted=accepted+1
                end
            end
        end
        return offered,accepted
    end
    local n,items=evaluate("item",V.PICKUP_COLLECTIBLE,C.NUM_COLLECTIBLES)
    local m,trinkets=evaluate("trinket",V.PICKUP_TRINKET,TrinketType.NUM_TRINKETS)
    assert(n==721 and m==188)
    local profiles,used=0,0
    local boss={x=p.x+120,y=p.y,vx=0,vy=0,size=18,hp=200,vulnerable=true,boss=true}
    for _,value in ipairs(activeList) do
        assert(Catalog.read("item",value).known)
        player.active,player.charged=value,true
        if Effects.active[value] then profiles=profiles+1 end
        local idle=Supplies.choose(player,p,room,s,{},{},{},100)
        local battle=Supplies.choose(player,p,room,nil,{boss},{boss},{blocked=true},100)
        if idle or battle then
            assert((idle or battle).id==value)
            assert(value~=C.COLLECTIBLE_PLAN_C and value~=C.COLLECTIBLE_R_KEY
                and value~=C.COLLECTIBLE_KAMIKAZE and value~=C.COLLECTIBLE_CLICKER)
            used=used+1
        end
        player.charged=false
        assert(not Supplies.choose(player,p,room,nil,{boss},{boss},{blocked=true},100))
    end
    return {offers=n+m,items=items,trinkets=trinkets,actives=#activeList,profiles=profiles,triggered=used}
end
