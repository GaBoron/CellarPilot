return function()
    local Catalog = include("catalog")
    local function check(kind, last, exclusions, first)
        local count = 0
        for id = first or 1, last do
            local record = Catalog.read(kind, id)
            local key = kind .. " " .. id
            if exclusions[id] then
                assert(not next(record), "reserved ID classified: " .. key)
            else
                assert(record.known, "missing " .. key)
                assert(not (record.safe and record.risk), "conflicting safety markers on " .. key)
                local effect = false
                for tag in pairs(record) do
                    if tag ~= "known" and tag ~= "safe" and tag ~= "risk" and tag ~= "random" then
                        effect = true
                    end
                end
                assert(effect, "missing effect on " .. key)
                count = count + 1
            end
        end
        assert(not next(Catalog.read(kind, last + 1)), "unknown ID classified: " .. kind)
        return count
    end
    local reserved = {
        [43]=true, [61]=true, [235]=true, [587]=true, [613]=true, [620]=true,
        [630]=true, [648]=true, [662]=true, [666]=true, [718]=true
    }
    local counts = {
        items = check("item", CollectibleType.NUM_COLLECTIBLES - 1, reserved),
        trinkets = check("trinket", TrinketType.NUM_TRINKETS - 1, {[47]=true}),
        cards = check("card", Card.NUM_CARDS - 1, {}),
        pills = check("pill", PillEffect.NUM_PILL_EFFECTS - 1, {}, 0)
    }
    local function item(id) return Catalog.read("item", id) end
    local C = CollectibleType
    local heart = item(C.COLLECTIBLE_SACRED_HEART)
    assert(heart.homing and heart.damage and heart.health and heart.tearsDown and not heart.tears)
    assert(item(C.COLLECTIBLE_PYROMANIAC).blastResist and not item(C.COLLECTIBLE_PYROMANIAC).explosion)
    assert(item(C.COLLECTIBLE_IPECAC).explosion and not item(C.COLLECTIBLE_IPECAC).safe)
    assert(item(C.COLLECTIBLE_MAGIC_FINGERS).coinTrigger and not item(C.COLLECTIBLE_MAGIC_FINGERS).coin)
    assert(item(C.COLLECTIBLE_BLOOD_RIGHTS).selfDamage and not item(C.COLLECTIBLE_BLOOD_RIGHTS).safe)
    assert(item(C.COLLECTIBLE_NECRONOMICON).roomDamage and item(C.COLLECTIBLE_NECRONOMICON).safe)
    assert(Catalog.read("trinket", TrinketType.TRINKET_RING_WORM).distorted)
    assert(Catalog.read("trinket", TrinketType.TRINKET_BROKEN_REMOTE).autoUse)
    assert(Catalog.read("card", Card.CARD_DEATH).roomDamage)
    assert(not Catalog.read("card", Card.CARD_SUICIDE_KING).safe)
    assert(Catalog.read("pill", 0).poison and Catalog.read("pill", 1).selfDamage)
    assert(Catalog.read("pill", PillEffect.PILLEFFECT_SPEED_DOWN).speedDown)
    assert(not Catalog.read("pill", PillEffect.PILLEFFECT_SPEED_DOWN).speed)
    assert(not next(Catalog.read("pill", -1)))
    assert(not next(Catalog.read("unrecognized", 1)))
    return counts
end
