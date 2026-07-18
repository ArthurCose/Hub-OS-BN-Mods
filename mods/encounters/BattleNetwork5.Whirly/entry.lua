function encounter_init(encounter)
    local ids = {
        "BattleNetwork5.Whirly.Enemy",
        "BattleNetwork5.Swirly.Enemy",
        "BattleNetwork5.Spiraly.Enemy",
    }

    local id = ids[math.random(#ids)]

    encounter
        :create_spawner(id, Rank.V1)
        :spawn_at(4, 1)
    encounter
        :create_spawner(id, Rank.V1)
        :spawn_at(6, 3)
end
