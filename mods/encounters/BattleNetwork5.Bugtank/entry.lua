local bugtank_id = "BattleNetwork5.Bugtank.Enemy"
local bugtank2_id = "BattleNetwork5.Bugtank2.Enemy"
local bugtank3_id = "BattleNetwork5.Bugtank3.Enemy"


function encounter_init(encounter)
    local rank = Rank.V1

    if math.random(2) == 1 then
        rank = Rank.EX
    end

    encounter
        :create_spawner(bugtank_id, rank)
        :spawn_at(4, 1)
    encounter
        :create_spawner(bugtank2_id, rank)
        :spawn_at(5, 2)
    encounter
        :create_spawner(bugtank3_id, rank)
        :spawn_at(6, 3)
end
