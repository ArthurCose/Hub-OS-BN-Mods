function encounter_init(mob)
    local rank = Rank.V1

    if math.random(2) == 1 then
        rank = Rank.EX
    end

    mob
        :create_spawner("BattleNetwork5.CanGuard.Enemy", rank)
        :spawn_at(4, 1)
    mob
        :create_spawner("BattleNetwork5.CanRaid.Enemy", rank)
        :spawn_at(5, 2)
    mob
        :create_spawner("BattleNetwork5.Canlada.Enemy", rank)
        :spawn_at(6, 3)
end
