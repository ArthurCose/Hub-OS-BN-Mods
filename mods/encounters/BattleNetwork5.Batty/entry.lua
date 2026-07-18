local batty_id = "BattleNetwork5.Batty.Enemy"
local fatty_id = "BattleNetwork5.Fatty.Enemy"
local gnarly_id = "BattleNetwork5.Gnarly.Enemy"


function encounter_init(encounter)
    encounter
        :create_spawner(batty_id, Rank.V1)
        :spawn_at(5, 2)
    encounter
        :create_spawner(batty_id, Rank.EX)
        :spawn_at(6, 2)

    encounter
        :create_spawner(fatty_id, Rank.V1)
        :spawn_at(5, 1)
    encounter
        :create_spawner(fatty_id, Rank.EX)
        :spawn_at(6, 1)

    encounter
        :create_spawner(gnarly_id, Rank.V1)
        :spawn_at(5, 3)
    encounter
        :create_spawner(gnarly_id, Rank.EX)
        :spawn_at(6, 3)
end
