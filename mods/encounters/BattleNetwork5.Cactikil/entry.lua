local cactikil_id = "BattleNetwork5.Cactikil.Enemy"
local cactroll_id = "BattleNetwork5.Cactroll.Enemy"
local cacter_id = "BattleNetwork5.Cacter.Enemy"


function encounter_init(encounter)
    encounter
        :create_spawner(cactikil_id, Rank.V1)
        :spawn_at(5, 2)
    encounter
        :create_spawner(cactikil_id, Rank.EX)
        :spawn_at(6, 2)

    encounter
        :create_spawner(cactroll_id, Rank.V1)
        :spawn_at(5, 1)
    encounter
        :create_spawner(cactroll_id, Rank.EX)
        :spawn_at(6, 1)

    encounter
        :create_spawner(cacter_id, Rank.V1)
        :spawn_at(5, 3)
    encounter
        :create_spawner(cacter_id, Rank.EX)
        :spawn_at(6, 3)

    Field.tile_at(3, 2):set_state(TileState.Broken)
end
