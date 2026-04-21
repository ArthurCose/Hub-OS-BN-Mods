---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"

local ATTACK_SFX = bn_assets.load_audio("drillarm1.ogg")
local PORTAL_ATTACK_SFX = bn_assets.load_audio("drillarm2.ogg")

---@class _BattleNetwork5.Drixol.Data
---@field attack number
---@field vertical_time number
---@field horizontal_time number
---@field idle_time number

---@param character Entity
local function resolve_portal_column(character)
  local enemies = Field.find_characters(function(o)
    return o:hittable() and not o:is_team(character:team()) and o:id() ~= character:id()
  end)

  while #enemies > 0 do
    local enemy = table.remove(enemies, math.random(#enemies))
    local x = enemy:current_tile():x()
    local tile = Field.tile_at(x, 0)

    if tile and not tile:is_reserved() then
      return x
    end
  end

  local valid_cols = {}

  for x = 0, Field.width() - 1 do
    local top_tile = Field.tile_at(x, 0)

    if top_tile and top_tile:is_reserved() then
      goto continue
    end

    for y = 0, Field.height() - 1 do
      local tile = Field.tile_at(x, y)

      if tile and not character:is_team(tile:team()) then
        valid_cols[#valid_cols + 1] = x
        break
      end
    end

    ::continue::
  end

  if #valid_cols > 0 then
    return valid_cols[math.random(#valid_cols)]
  end

  return math.random(0, Field.width() - 1)
end

---@param character Entity
---@param data _BattleNetwork5.Drixol.Data
local function create_attack_action(character, data)
  local action = Action.new(character, "ATTACK_START")
  action:set_lockout(ActionLockout.new_sequence())
  action:allow_auto_tile_reservation(false)

  local original_tile = character:current_tile()

  local animation = character:animation()

  local remaining_time = 30
  local lock_in_step = action:create_step()
  lock_in_step.on_update_func = function()
    if remaining_time > 0 then
      remaining_time = remaining_time - 1
    else
      lock_in_step:complete_step()

      Resources.play_audio(ATTACK_SFX)

      animation:set_state("FORWARD")
      animation:set_playback(Playback.Loop)
      character:ignore_hole_tiles(true)
      character:ignore_negative_tile_effects(true)
    end
  end

  local movement_target_tile

  local forward_step = action:create_step()
  local moved = false
  forward_step.on_update_func = function()
    if character:is_moving() then
      return
    end

    if moved then
      character:set_counterable(false)
    end

    moved = true

    local next_tile = character:get_tile(character:facing(), 1)
    movement_target_tile = next_tile

    if next_tile then
      character:slide(next_tile, data.horizontal_time)
      return
    end

    forward_step:complete_step()
  end

  local portal_step = action:create_step()
  portal_step.on_update_func = function()
    portal_step.on_update_func = nil

    local x = resolve_portal_column(character)

    local spell = Spell.new()
    spell:sprite():copy_from(character:sprite())

    local spell_anim = spell:animation()
    spell_anim:copy_from(character:animation())
    spell_anim:set_state("PORTAL")
    spell_anim:on_complete(function()
      spell:delete()
    end)

    character:hide()
    character:enable_hitbox(false)

    spell_anim:on_frame(5, function()
      portal_step:complete_step()

      Resources.play_audio(PORTAL_ATTACK_SFX)

      animation:set_state("DOWN")
      animation:set_playback(Playback.Loop)

      spell:current_tile():add_entity(character)
    end)

    action:on_end(function()
      spell:delete()
    end)

    local tile = Field.tile_at(x, 0) --[[@as Tile]]

    tile:reserve_for(spell)

    Field.spawn(spell, tile)
  end

  local down_step = action:create_step()
  local moved = false
  down_step.on_update_func = function()
    if character:is_moving() then
      return
    end

    if moved then
      character:reveal()
      character:enable_hitbox()
    end

    moved = true

    local next_tile = character:get_tile(Direction.Down, 1)

    movement_target_tile = next_tile

    if next_tile then
      character:slide(next_tile, data.vertical_time)
      return
    end

    down_step:complete_step()
  end

  action.can_move_to_func = function(tile)
    return tile == movement_target_tile
  end

  action.on_execute_func = function()
    character:set_counterable(true)
  end

  local previous_tile = character:current_tile()
  action.on_update_func = function()
    -- avoid bumping into same team characters
    local tile = character:current_tile()

    if previous_tile == tile then
      return
    end

    previous_tile = tile

    tile:find_characters(function(o)
      if o:is_team(character:team()) and o:id() ~= character:id() and o:hittable() then
        action:end_action()
      end

      return false
    end)
  end

  local drag_immunity = AuxProp.new():declare_immunity(Hit.Drag)
  character:add_aux_prop(drag_immunity)

  action.on_action_end_func = function()
    character:set_counterable(false)

    if character:deleted() then
      return
    end

    character:ignore_hole_tiles(false)
    character:ignore_negative_tile_effects(false)

    -- reveal and enable hitbox in case we ended the action early
    character:reveal()
    character:enable_hitbox()

    -- spawn movement particle
    local move_particle = bn_assets.MobMove.new("MEDIUM_END")
    local movement_offset = character:movement_offset()
    move_particle:set_offset(movement_offset.x, movement_offset.y - character:height() // 2)

    Field.spawn(move_particle, character:current_tile())

    character:cancel_movement()
    original_tile:add_entity(character)
    character:remove_aux_prop(drag_immunity)
  end

  return action
end

---@param character Entity
local function has_enemies_ahead(character)
  local current_tile = character:current_tile()
  local is_ahead

  if character:facing() == Direction.Left then
    is_ahead = function(o)
      local tile = o:current_tile()
      return tile:x() < current_tile:x() and tile:y() == current_tile:y()
    end
  else
    is_ahead = function(o)
      local tile = o:current_tile()
      return tile:x() > current_tile:x() and tile:y() == current_tile:y()
    end
  end

  local enemies_ahead = false

  Field.find_characters(function(o)
    if o:hittable() and not o:is_team(character:team()) and is_ahead(o) then
      enemies_ahead = true
    end
    return false
  end)

  return enemies_ahead
end

---Note: this reserves tiles
---@param character Entity
---@param hit_props HitProps
local function spawn_contact_spell(character, hit_props)
  local spell = Spell.new(character:team())
  spell:set_hit_props(hit_props)
  spell:set_auto_reserve(true)

  spell.on_update_func = function()
    if character:deleted() then
      spell:delete()
      return
    end

    character:current_tile():add_entity(spell)
    spell:attack_tile()
  end

  Field.spawn(spell, 0, 0)
  return spell
end

---@param character Entity
---@param data _BattleNetwork5.Drixol.Data
return function(character, data)
  character:set_texture(TEXTURE)
  character:load_animation(ANIM_PATH)
  character:set_height(40) -- intentionally smaller than idle, fits more animation states

  character:add_aux_prop(StandardEnemyAux.new())

  local animation = character:animation()

  character.on_idle_func = function()
    if not character:deleted() then
      animation:set_state("IDLE")
      animation:set_playback(Playback.Loop)
    end
  end
  character:set_idle()

  character.on_spawn_func = function()
    spawn_contact_spell(
      character,
      HitProps.new(
        data.attack,
        Hit.Flinch | Hit.Flash | Hit.PierceGuard,
        Element.Break,
        character:context()
      )
    )
  end

  local idle_delay = data.idle_time
  local move_direction = Direction.Up
  local attacked = true

  ---@type Tile?
  local extra_reservation

  character.on_update_func = function()
    if extra_reservation and character:current_tile() == extra_reservation then
      extra_reservation:remove_reservation_for(character)
      extra_reservation = nil
    end

    if character:is_moving() or character:has_actions() then
      return
    end

    if extra_reservation then
      extra_reservation:remove_reservation_for(character)
      extra_reservation = nil
    end

    -- try attacking
    if not attacked and has_enemies_ahead(character) then
      character:queue_action(create_attack_action(character, data))
      attacked = true
      idle_delay = data.idle_time
      return
    end

    -- handle idle
    if idle_delay > 0 then
      idle_delay = idle_delay - 1
      return
    end

    -- we can try attacking again just before we move, even if we've already attacked
    if attacked and has_enemies_ahead(character) then
      character:queue_action(create_attack_action(character, data))
      attacked = true
      idle_delay = data.idle_time
      return
    end

    -- try moving
    local next_tile = character:get_tile(move_direction, 1)

    if not next_tile or not character:can_move_to(next_tile) then
      move_direction = Direction.reverse(move_direction)
      next_tile = character:get_tile(move_direction, 1)
    end

    -- prepare to idle whether we move or not
    attacked = false
    move_direction = Direction.reverse(move_direction)
    idle_delay = data.idle_time

    if not next_tile or not character:can_move_to(next_tile) then
      return
    end

    character:slide(next_tile, data.vertical_time)

    next_tile:reserve_for(character)
    extra_reservation = next_tile
  end
end
