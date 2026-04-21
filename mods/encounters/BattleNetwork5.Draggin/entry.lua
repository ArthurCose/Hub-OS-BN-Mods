function encounter_init(mob)
    -- using the same ID, as they don't properly take turns between IDs,
    -- BN5 doesn't spawn cross ID viruses anyway

    local ids = {
        "BattleNetwork5.Draggin.Enemy",
        "BattleNetwork5.Draglet.Enemy",
        "BattleNetwork5.Draggy.Enemy",
    }

    local id = ids[math.random(#ids)]

    mob
        :create_spawner(id, Rank.V1)
        :spawn_at(4, 1)
    mob
        :create_spawner(id, Rank.EX)
        :spawn_at(6, 3)
end
