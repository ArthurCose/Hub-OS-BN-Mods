local batty_id = "BattleNetwork5.Batty.Enemy"
local fatty_id = "BattleNetwork5.Fatty.Enemy"
local gnarly_id = "BattleNetwork5.Gnarly.Enemy"


function encounter_init(mob)
    mob
        :create_spawner(batty_id, Rank.V1)
        :spawn_at(5, 2)
    mob
        :create_spawner(batty_id, Rank.EX)
        :spawn_at(6, 2)

    mob
        :create_spawner(fatty_id, Rank.V1)
        :spawn_at(5, 1)
    mob
        :create_spawner(fatty_id, Rank.EX)
        :spawn_at(6, 1)

    mob
        :create_spawner(gnarly_id, Rank.V1)
        :spawn_at(5, 3)
    mob
        :create_spawner(gnarly_id, Rank.EX)
        :spawn_at(6, 3)
end
