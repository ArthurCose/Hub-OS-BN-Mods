local character_id = "BattleNetwork3.Ratty.Enemy"

function encounter_init(encounter)
    encounter:set_music("music.mid", 0, 0)

    encounter:create_spawner(character_id, Rank.V1)
        :spawn_at(4, 1)
    encounter:create_spawner(character_id, Rank.V2)
        :spawn_at(5, 2)
    encounter:create_spawner(character_id, Rank.V3)
        :spawn_at(4, 3)
end
