local ids = {
    "BattleNetwork5.Dominerd.Enemy",
    "BattleNetwork5.Dominerd2.Enemy",
    "BattleNetwork5.Dominerd3.Enemy",
}

function encounter_init(encounter)
    local id = ids[math.random(#ids)]
    local rank = Rank.V1

    if math.random(2) == 1 then
        rank = Rank.EX
    end

    encounter
        :create_spawner(id, rank)
        :spawn_at(4, 3)

    encounter
        :create_spawner(id, rank)
        :spawn_at(6, 1)
end
