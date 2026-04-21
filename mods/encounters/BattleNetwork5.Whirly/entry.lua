function encounter_init(mob)
    local ids = {
        "BattleNetwork5.Whirly.Enemy",
        "BattleNetwork5.Swirly.Enemy",
        "BattleNetwork5.Spiraly.Enemy",
    }

    local id = ids[math.random(#ids)]

    mob
        :create_spawner(id, Rank.V1)
        :spawn_at(4, 1)
    mob
        :create_spawner(id, Rank.V1)
        :spawn_at(6, 3)
end
