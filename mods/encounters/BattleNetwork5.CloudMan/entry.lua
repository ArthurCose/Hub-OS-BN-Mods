---@param encounter Encounter
function encounter_init(encounter)
  encounter:create_spawner("BattleNetwork5.CloudMan.Enemy", Rank.Omega)
      :spawn_at(6, 2)
end
