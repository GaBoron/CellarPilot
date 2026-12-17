-- Use live capabilities as well as starting traits. Transformations and
-- revived characters can change both health rules and movement mid-floor.
local Character = {}
local T,C=PlayerType,CollectibleType

function Character.read(player)
    local id=player:GetPlayerType()
    local red,soul=player:GetHearts(),player:GetSoulHearts()
    local keeper=id==T.PLAYER_KEEPER or id==T.PLAYER_KEEPER_B
    local lost=id==T.PLAYER_THELOST or id==T.PLAYER_THELOST_B
        or id==T.PLAYER_JACOB2_B or player:GetEffects():HasNullEffect(NullItemID.ID_LOST_CURSE)
    local twins=id==T.PLAYER_JACOB or id==T.PLAYER_ESAU
    local fragile=lost or keeper or twins or id==T.PLAYER_EDEN_B or id==T.PLAYER_JACOB_B
        or id==T.PLAYER_THEFORGOTTEN_B or id==T.PLAYER_THESOUL_B
    local eve=id==T.PLAYER_EVE or player:HasCollectible(C.COLLECTIBLE_WHORE_OF_BABYLON)
    local preserve=eve and soul>=4 and red<=(id==T.PLAYER_EVE and 2 or 1)
    local full=id==T.PLAYER_ISAAC_B and player:GetCollectibleCount()>=
        (player:HasCollectible(C.COLLECTIBLE_BIRTHRIGHT) and 12 or 8)
    local canPay=not fragile and not preserve and id~=T.PLAYER_MAGDALENE_B
        and not player:HasCollectible(C.COLLECTIBLE_CURSE_OF_THE_TOWER)
    return {
        id=id,red=red,soul=soul,hp=red+soul,maxRed=player:GetMaxHearts(),
        lost=lost,keeper=keeper,fragile=fragile,twins=twins,preserve=preserve,
        critical=lost or red+soul<=2, flying=player.CanFly,
        full=full,craft=id==T.PLAYER_CAIN_B,merchant=id==T.PLAYER_KEEPER_B,
        soulCharge=id==T.PLAYER_BETHANY, redCharge=id==T.PLAYER_BETHANY_B,
        bloodBonus=id==T.PLAYER_SAMSON or player:HasCollectible(C.COLLECTIBLE_BLOODY_LUST)
            or player:HasCollectible(C.COLLECTIBLE_PIGGY_BANK) or player:HasCollectible(C.COLLECTIBLE_HABIT),
        canTrade=not fragile and red+soul>2,
        canDonate=canPay and red>=5,
        canSacrifice=canPay
    }
end

return Character
