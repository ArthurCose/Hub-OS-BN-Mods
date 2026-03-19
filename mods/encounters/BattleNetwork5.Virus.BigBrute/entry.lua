---@param encounter Encounter
function encounter_init(encounter)
    encounter
        :create_spawner("BattleNetwork5.Character.BigBrute", Rank.V1)
        :spawn_at(4, 1)
    encounter
        :create_spawner("BattleNetwork5.Character.BigBrute", Rank.V2)
        :spawn_at(5, 2)
    encounter
        :create_spawner("BattleNetwork5.Character.BigBrute", Rank.V3)
        :spawn_at(6, 3)
end
