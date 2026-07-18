local metrid_id = "BattleNetwork3.Metrid.Enemy"

---@param encounter Encounter
function encounter_init(encounter)
    encounter:create_spawner(metrid_id, Rank.V1):spawn_at(4, 1)
    encounter:create_spawner(metrid_id, Rank.V2):spawn_at(4, 2) -- metrod
    encounter:create_spawner(metrid_id, Rank.V3):spawn_at(4, 3) -- metrodo

    encounter:create_spawner(metrid_id, Rank.Omega):spawn_at(6, 1)
    encounter:create_spawner(metrid_id, Rank.NM):spawn_at(6, 3)
end
