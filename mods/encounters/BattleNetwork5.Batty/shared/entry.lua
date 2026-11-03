---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"
local SHADOW_TEXTURE = Resources.load_texture("shadow.png")

local FLY_HEIGHT = 40

local PULSAR_SFX = bn_assets.load_audio("sonar.ogg")
local PULSAR_BOUNCE_SFX = bn_assets.load_audio("elecpulse.ogg")

local PULSAR_TEXTURE = bn_assets.load_texture("pulsar.png")
local PULSAR_ANIM_PATH = bn_assets.fetch_animation_path("pulsar.animation")
local PULSAR_BOUNCE_TEXTURE = bn_assets.load_texture("pulsar_bounce.png")
local PULSAR_BOUNCE_ANIM_PATH = bn_assets.fetch_animation_path("pulsar_bounce.animation")

---@class _BattleNetwork5.Batty.Data
---@field attack number
---@field attack_slide_time number
---@field statuses Hit[]
---@field flight_time number
---@field air_time number
---@field ground_time number

local DIRECTIONS = {
  Direction.Up,
  Direction.UpRight,
  Direction.Right,
  Direction.DownRight,
  Direction.Down,
  Direction.DownLeft,
  Direction.Left,
  Direction.UpLeft,
}

---@param team Team
---@param hit_props HitProps
---@param tile Tile
local function spawn_pulsar_bounce(team, hit_props, tile)
  Resources.play_audio(PULSAR_BOUNCE_SFX)

  local spell = Spell.new(team)
  spell:set_hit_props(hit_props)
  spell:set_tile_highlight(Highlight.Solid)
  spell:set_texture(PULSAR_BOUNCE_TEXTURE)

  local animation = spell:animation()
  animation:load(PULSAR_BOUNCE_ANIM_PATH)
  animation:set_state("DEFAULT")
  animation:on_complete(function()
    spell:delete()
  end)

  spell.on_update_func = function()
    spell:attack_tile()

    for _, direction in ipairs(DIRECTIONS) do
      spell:attack_tile(spell:get_tile(direction, 1))
    end
  end

  Field.spawn(spell, tile)
end

---@param character Entity
---@param data _BattleNetwork5.Batty.Data
local function spawn_pulsar(character, data)
  local spawn_tile = character:get_tile(character:facing(), 1)

  if not spawn_tile then
    return
  end

  Resources.play_audio(PULSAR_SFX)

  local spell = Spell.new(character:team())
  spell:set_facing(character:facing())
  spell:set_tile_highlight(Highlight.Solid)
  spell:set_texture(PULSAR_TEXTURE)
  spell:set_elevation(16)

  local animation = spell:animation()
  animation:load(PULSAR_ANIM_PATH)
  animation:set_state("DEFAULT")
  animation:set_playback(Playback.Loop)

  -- resolve hit_props
  local status = Hit.None

  if #data.statuses > 0 then
    status = data.statuses[math.random(#data.statuses)]
  end

  local hit_props = HitProps.new(
    data.attack,
    Hit.Flinch | status,
    Element.None,
    character:context()
  )

  spell:set_hit_props(hit_props)

  spell.on_update_func = function()
    spell:attack_tile()

    local next_tile = spell:get_tile(spell:facing(), 1)

    if next_tile then
      spell:slide(next_tile, data.attack_slide_time)
    else
      spell:delete()
    end
  end

  spell.on_collision_func = function(self, other)
    spell:delete()

    if Obstacle.from(other) then
      spawn_pulsar_bounce(spell:team(), hit_props, other:current_tile())
    end
  end

  Field.spawn(spell, spawn_tile)
end

---@param character Entity
---@param data _BattleNetwork5.Batty.Data
local function create_attack_action(character, data)
  local action = Action.new(character)
  action:set_lockout(ActionLockout.new_sequence())

  local animation = character:animation()

  local start_step = action:create_step()
  start_step.on_update_func = function()
    start_step.on_update_func = nil

    animation:set_state("ATTACK_START")
    animation:on_complete(function()
      start_step:complete_step()

      animation:set_state("COUNTERABLE")
      animation:set_playback(Playback.Loop)
      character:set_counterable(true)
    end)
  end

  local counterable_step = action:create_step()
  local counterable_time = 0
  counterable_step.on_update_func = function()
    if counterable_time < 14 then
      counterable_time = counterable_time + 1
    else
      counterable_step:complete_step()
      character:set_counterable(false)
    end
  end

  local attack_step = action:create_step()
  attack_step.on_update_func = function()
    attack_step.on_update_func = nil
    animation:set_state("ATTACK")
    animation:on_complete(function()
      attack_step:complete_step()
      spawn_pulsar(character, data)

      animation:set_state("ATTACK_LOOP")
      animation:set_playback(Playback.Loop)
    end)
  end

  local attack_end_step = action:create_step()
  local attack_end_time = 0
  attack_end_step.on_update_func = function()
    if attack_end_time < 15 then
      attack_end_time = attack_end_time + 1
    else
      attack_end_step:complete_step()
    end
  end

  return action
end

---@param character Entity
local function has_enemy_ahead(character)
  local is_ahead
  local current_tile = character:current_tile()
  local character_x = current_tile:x()
  local character_y = current_tile:y()

  if character:facing() == Direction.Right then
    is_ahead = function(other)
      local tile = other:current_tile()
      return tile:y() == character_y and tile:x() > character_x
    end
  else
    is_ahead = function(other)
      local tile = other:current_tile()
      return tile:y() == character_y and tile:x() < character_x
    end
  end

  local has_enemy_ahead = false
  Field.find_characters(function(other)
    if not other:is_team(character:team()) and other:hittable() and is_ahead(other) then
      has_enemy_ahead = true
    end
    return false
  end)

  return has_enemy_ahead
end

---@param character Entity
---@param data _BattleNetwork5.Batty.Data
return function(character, data)
  character:set_texture(TEXTURE)
  character:load_animation(ANIM_PATH)
  character:set_shadow(SHADOW_TEXTURE)
  character:set_height(40)
  character:ignore_hole_tiles()
  character:ignore_negative_tile_effects()

  character:add_aux_prop(StandardEnemyAux.new())

  local animation = character:animation()

  character.on_idle_func = function()
    if not character:deleted() then
      animation:set_state("DEFAULT")
      animation:set_playback(Playback.Loop)
    end
  end
  character:set_idle()

  local start_delay = 40
  local attacked = false

  character.on_spawn_func = function()
    -- offset based on tile position
    local spawn_tile_y = character:current_tile():y()

    if character:facing() ~= Direction.Left then
      spawn_tile_y = Field.height() - spawn_tile_y - 1
    end

    start_delay = start_delay + 10 * spawn_tile_y
  end

  local state = "grounded"
  local state_remaining_time = data.ground_time
  local state_max_time = state_remaining_time
  local next_state_map = {
    grounded = { next = "flying", duration = data.flight_time },
    flying = { next = "floating", duration = data.air_time },
    floating = { next = "descending", duration = data.flight_time },
    descending = { next = "grounded", duration = data.ground_time },
  }

  character.on_update_func = function()
    if start_delay > 0 then
      start_delay = start_delay - 1
      return
    end

    if character:has_actions() then
      state_remaining_time = state_max_time
      return
    end

    if state_remaining_time <= 0 then
      local next_data = next_state_map[state]
      state = next_data.next
      state_remaining_time = next_data.duration
      state_max_time = state_remaining_time

      character:enable_hitbox(state == "grounded")
    end

    state_remaining_time = state_remaining_time - 1

    if state == "grounded" then
      if not attacked and has_enemy_ahead(character) then
        character:queue_action(create_attack_action(character, data))
        attacked = true
      end

      character:set_elevation(0)
    elseif state == "flying" then
      local elevation_multiplier = 1 - state_remaining_time / state_max_time
      character:set_elevation(elevation_multiplier * FLY_HEIGHT)
      attacked = false
    elseif state == "floating" then
      character:set_elevation(FLY_HEIGHT)
    elseif state == "descending" then
      local elevation_multiplier = state_remaining_time / state_max_time
      character:set_elevation(elevation_multiplier * FLY_HEIGHT)
    end
  end
end
