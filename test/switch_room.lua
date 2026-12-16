-- Reduced reproduction of a recurring engine stall. Both ordinary
-- and special controllers must visit all plates while turrets persist.
return function(id,route,seed,player,room,game,entities,entity,step,move,vec,distance,status)
    math.randomseed(seed)
    local T=PlayerType
    function player:GetPlayerType() return id end
    player.ControllerIndex=0
    player.MoveSpeed=math.random(85,135)/100
    player.CanFly=id==T.PLAYER_AZAZEL or id==T.PLAYER_THELOST or id==T.PLAYER_THELOST_B
    player.Position=vec(math.random(1,13)*40,160)
    if id==T.PLAYER_THEFORGOTTEN_B or id==T.PLAYER_JACOB then
        local other=setmetatable({},{__index=player})
        function other:GetPlayerType()
            return id==T.PLAYER_JACOB and T.PLAYER_ESAU or T.PLAYER_THESOUL_B
        end
        function other:GetOtherTwin() return player end
        function player:GetOtherTwin() return other end
        function game:GetNumPlayers() return 2 end
        function Isaac.GetPlayer(i) return i==0 and player or other end
    end
    game.greed=route==12
    if game.greed then game:GetLevel().GreedModeWave=1 end
    local plates={}
    local function add(x,y)
        plates[y*15+x]={State=0,GetType=function() return GridEntityType.GRID_PRESSURE_PLATE end,
            GetVariant=function() return 0 end}
    end
    add(math.random(1,4),math.random(1,3))
    add(math.random(10,13),math.random(1,3))
    add(math.random(1,4),math.random(5,7))
    add(math.random(10,13),math.random(5,7))
    function room:GetGridEntity(i) return plates[i] end
    for _,row in ipairs({2,6}) do
        local turret=entity(EntityType.ENTITY_CONSTANT_STONE_SHOOTER,280,40*row,14)
        turret.HitPoints=1
        function turret:IsActiveEnemy() return true end
        function turret:IsVulnerableEnemy() return false end
        entities[#entities+1]=turret
    end
    if not game.greed then
        for _=2,route do step(Keyboard.KEY_F9) end
    end
    local target=game.greed and "Greed" or include("routes").names[route]
    local left=4
    for t=1,750 do
        step(t==1 and Keyboard.KEY_F8 or nil)
        if not status():find("/ "..target.."]",1,true) then error("incorrect route: "..status()) end
        move(player.Size)
        for index,plate in pairs(plates) do
            if plate.State==0 and distance(player.Position,room:GetGridPosition(index))<12 then
                plate.State,left=3,left-1
            end
        end
        if left==0 then return t,0 end
    end
    return 750,left
end
