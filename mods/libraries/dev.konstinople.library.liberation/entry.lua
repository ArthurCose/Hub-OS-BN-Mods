---@class dev.konstinople.library.liberation
local Lib = {

}

local ALLOWED_TILE_STATES = {
  [TileState.Normal] = true
}

---@param tile_state TileState
function Lib.allow_spawn_on(tile_state)
  ALLOWED_TILE_STATES[tile_state] = true
end

---@param encounter Encounter
---@param terrain Liberation.TerrainString
function Lib.apply_spawn_positions_for_terrain(encounter, terrain)
  local spawn_positions

  if terrain == "advantage" then
    spawn_positions = {
      { 2, 2 },
      { 3, 3 },
      { 3, 1 },
      { 1, 1 },
      { 1, 3 },
      { 4, 2 },
      { 4, 1 },
      { 4, 3 },
      { 2, 1 },
      { 2, 3 },
      { 3, 2 },
      { 1, 2 },
    }
  elseif terrain == "disadvantage" then
    spawn_positions = {
      { 1, 2 },
      { 2, 3 },
      { 2, 1 },
      { 1, 1 },
      { 1, 3 },
      { 2, 2 },
    }
  elseif terrain == "surrounded" then
    spawn_positions = {
      { 3, 2 },
      { 4, 2 },
      { 3, 1 },
      { 4, 3 },
      { 3, 3 },
      { 4, 1 },
    }
  else
    spawn_positions = {
      { 2, 2 },
      { 1, 3 },
      { 1, 1 },
      { 3, 3 },
      { 3, 1 },
      { 1, 2 },
      { 3, 2 },
      { 2, 1 },
      { 2, 3 },
    }
  end

  -- resolve valid positions
  local valid_positions = {}

  for i = 1, #spawn_positions do
    local position = spawn_positions[i]
    local tile = Field.tile_at(position[1], position[2])

    if tile and not tile:is_reserved() and ALLOWED_TILE_STATES[tile:state()] then
      valid_positions[#valid_positions + 1] = position
    end
  end

  if #valid_positions == 0 then
    -- loosen requirements
    for i = 1, #spawn_positions do
      local position = spawn_positions[i]
      local tile = Field.tile_at(position[1], position[2])

      if tile and not tile:is_reserved() then
        valid_positions[#valid_positions + 1] = position
      end
    end
  end

  local spawn_i = 0
  for i = 0, encounter:player_count() - 1 do
    if encounter:marked_spectator(i) then
      goto continue
    end

    spawn_i = spawn_i % #valid_positions + 1
    local position = valid_positions[spawn_i]
    encounter:spawn_player(i, position[1], position[2])

    ::continue::
  end
end

local function apply_basic_terrain(red_end_x)
  for y = 0, Field.height() - 1 do
    for x = 0, red_end_x do
      Field.tile_at(x, y):set_team(Team.Red, Direction.Right)
    end

    for x = red_end_x + 1, Field.width() - 1 do
      Field.tile_at(x, y):set_team(Team.Blue, Direction.Left)
    end
  end
end

---Sets teams on tiles
---@param terrain Liberation.TerrainString
function Lib.apply_terrain(terrain)
  if terrain == "advantage" then
    apply_basic_terrain(4)
  elseif terrain == "disadvantage" then
    apply_basic_terrain(2)
  elseif terrain == "surrounded" then
    for y = 0, Field.height() - 1 do
      for x = 0, 2 do
        Field.tile_at(x, y):set_team(Team.Blue, Direction.Right)
      end

      Field.tile_at(3, y):set_team(Team.Red, Direction.Left)
      Field.tile_at(4, y):set_team(Team.Red, Direction.Right)

      for x = Field.width() - 3, Field.width() - 1 do
        Field.tile_at(x, y):set_team(Team.Blue, Direction.Left)
      end
    end
  else
    apply_basic_terrain(3)
  end
end

---@param encounter Encounter
---@param data Liberation.EncounterData
function Lib.resolve_spectators(encounter, data)
  for i = 0, encounter:player_count() - 1 do
    if data.spectators[i] then
      encounter:mark_spectator(i)
    end
  end
end

---@param data Liberation.EncounterData
function Lib.apply_statuses(data)
  if not data.start_invincible then
    return
  end

  local artifact = Artifact.new()
  artifact.on_battle_start_func = function()
    Field.find_players(function(player)
      player:apply_status(Hit.Invincible, 512)
      return false
    end)

    artifact:delete()
  end
end

---Restores health from data,
---and sends the final health back to the server when battle ends.
---@param entity Entity
---@param encounter Encounter
---@param data Liberation.EncounterData
function Lib.sync_enemy_health(entity, encounter, data)
  if data.max_health then
    entity:boost_max_health(data.max_health - entity:max_health())
  end

  if data.health then
    entity:set_health(data.health)
  end

  local function send_health_update()
    local health = 0

    if not entity:deleted() then
      health = entity:health()
    end

    encounter:send_to_server({ health = health })
  end

  local artifact = Artifact.new()
  local component = artifact:create_component(Lifetime.CardSelectOpen)
  component.on_update_func = send_health_update

  encounter:on_battle_end(send_health_update)
end

---@param encounter Encounter
function Lib.pause_on_end(encounter)
  encounter:on_battle_end(function()
    -- pause everything at battle end
    local dummy = Artifact.new()
    local action = Action.new(dummy)
    action:set_lockout(ActionLockout.new_sequence())

    -- lock indefinitely
    action:create_step()

    local card_properties = CardProperties.new()
    card_properties.time_freeze = true
    card_properties.skip_time_freeze_intro = true
    action:set_card_properties(card_properties)

    dummy:queue_action(action)
    Field.spawn(dummy, 0, 0)
  end)
end

---@param encounter Encounter
---@param data Liberation.EncounterData
function Lib.init(encounter, data)
  Lib.pause_on_end(encounter)
  Lib.resolve_spectators(encounter, data)
  Lib.apply_spawn_positions_for_terrain(encounter, data.terrain)
  Lib.apply_terrain(data.terrain)
  Lib.apply_statuses(data)
  encounter:enable_automatic_turn_end(true)
  encounter:set_turn_limit(3)
end

return Lib
