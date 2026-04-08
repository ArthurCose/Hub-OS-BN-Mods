---@param encounter Encounter
function encounter_init(encounter)
    encounter
        :create_spawner("BattleNetwork5.TinHawk.Enemy", Rank.V1)
        :spawn_at(4, 1)
    encounter
        :create_spawner("BattleNetwork5.TinHawk.Enemy", Rank.V2)
        :spawn_at(5, 2)
    encounter
        :create_spawner("BattleNetwork5.TinHawk.Enemy", Rank.V3)
        :spawn_at(6, 3)
end
