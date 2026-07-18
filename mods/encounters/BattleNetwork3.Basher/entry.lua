local character_id = "BattleNetwork3.Basher.Enemy"

function encounter_init(encounter)
    encounter:create_spawner(character_id, Rank.V1):spawn_at(5, 2)
end
