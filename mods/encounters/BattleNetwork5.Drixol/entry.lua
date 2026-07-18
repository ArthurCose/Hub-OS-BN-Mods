local drixol_id = "BattleNetwork5.Drixol.Enemy"
local drixor_id = "BattleNetwork5.Drixor.Enemy"
local drixa_id = "BattleNetwork5.Drixa.Enemy"


function encounter_init(encounter)
    local rank = Rank.V1

    if math.random(2) == 1 then
        rank = Rank.EX
    end

    encounter
        :create_spawner(drixol_id, rank)
        :spawn_at(4, 1)
    encounter
        :create_spawner(drixor_id, rank)
        :spawn_at(5, 2)
    encounter
        :create_spawner(drixa_id, rank)
        :spawn_at(6, 3)
end
