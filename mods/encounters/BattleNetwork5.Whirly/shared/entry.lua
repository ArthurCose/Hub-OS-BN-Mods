---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"

-- not the right sound, but hopefully not noticeable
local ATTACK_SFX = bn_assets.load_audio("aqua_stream.ogg")

---@class _BattleNetwork5.Whirly.Data
---@field attack number
---@field slide_time number
---@field attack_slide_time number

---@param character Entity
---@param direction Direction
local function get_attack_movement(character, direction)
  local tile_ahead = character:get_tile(direction, 1)

  -- avoid edge tiles
  if not tile_ahead or tile_ahead:is_edge() then
    return nil
  end

  -- avoid bumping into obstacles
  local contains_obstacle = false
  tile_ahead:find_obstacles(function(o)
    if o:owner() then
      contains_obstacle = true
    end
    return false
  end)

  if contains_obstacle then
    return nil
  end

  -- avoid bumping into teammates
  local contains_teammate = false
  tile_ahead:find_characters(function(c)
    if character:is_team(c:team()) and c:hittable() then
      contains_teammate = true
    end
    return false
  end)

  if contains_teammate then
    return nil
  end

  return tile_ahead
end

---@param character Entity
---@param home_tile Tile
local function create_warp_home_action(character, home_tile)
  local action = Action.new(character)
  action:set_lockout(ActionLockout.new_sequence())

  local step = action:create_step()

  local movement_offset = character:movement_offset()
  character:cancel_movement()
  character:set_movement_offset(0, 0)
  character:set_offset(movement_offset.x, movement_offset.y)

  local prev_tile = character:current_tile()

  -- telegraph movement
  local home_particle = bn_assets.MobMove.new("MEDIUM_START")
  home_particle:set_offset(0, -character:height() // 2)
  home_particle:animation():on_frame(2, function()
    -- spawn another movement particle
    local prev_particle = bn_assets.MobMove.new("MEDIUM_END")
    prev_particle:set_offset(movement_offset.x, movement_offset.y - character:height() // 2)
    Field.spawn(prev_particle, prev_tile)

    -- warp back
    character:set_offset(0, 0)
    home_tile:add_entity(character)
    character:set_facing(home_tile:facing())

    local anim = character:animation()
    anim:set_state("ATTACK_END")
    anim:on_complete(function()
      step:complete_step()
    end)
  end)

  Field.spawn(home_particle, home_tile)

  return action
end

---@param character Entity
---@param data _BattleNetwork5.Whirly.Data
---@param reserved_exclude_list EntityId[]
local function create_attack_action(character, data, reserved_exclude_list)
  local action = Action.new(character, "COUNTERABLE")
  action:set_lockout(ActionLockout.new_sequence())
  action:allow_auto_tile_reservation(false)

  local original_tile = character:current_tile()
  local animation = character:animation()

  ---@type Tile?
  local target_tile
  action.can_move_to_func = function(tile)
    return tile == target_tile
  end

  local counterable_step = action:create_step()
  local warped = false

  local function setup_warp()
    local tiles = Field.find_tiles(function(tile)
      if
          tile:is_edge() or
          tile:team() ~= character:team() or
          tile:facing() ~= character:facing() or
          tile:is_reserved(reserved_exclude_list)
      then
        return false
      end

      local tile_ahead = tile:get_tile(tile:facing(), 1)

      if not tile_ahead or tile_ahead:team() == tile:team() then
        return false
      end

      -- we want to spawn by an edge panel
      local above_tile = tile:get_tile(Direction.Up, 1)

      if above_tile and above_tile:is_edge() then
        return true
      end

      -- we want to spawn by an edge panel
      local below_tile = tile:get_tile(Direction.Down, 1)

      if below_tile and below_tile:is_edge() then
        return true
      end

      return false
    end)

    if #tiles == 0 then
      action:end_action()
      return
    end

    warped = true

    local dest_tile = tiles[math.random(#tiles)]

    dest_tile:reserve_for(character)

    local ended = false
    action:on_end(function()
      ended = true
    end)

    local poof_start = bn_assets.MobMove.new("MEDIUM_START")
    poof_start:set_offset(0, -character:height() // 2)

    local poof_anim = poof_start:animation()
    poof_anim:on_frame(2, function()
      dest_tile:remove_reservation_for(character)

      if ended then
        return
      end

      local poof_end = bn_assets.MobMove.new("MEDIUM_END")
      poof_end:set_offset(0, -character:height() // 2)
      Field.spawn(poof_end, character:current_tile())

      dest_tile:add_entity(character)

      character:set_counterable(false)
      counterable_step:complete_step()

      animation:set_state("ATTACK")
      animation:set_playback(Playback.Loop)
      Resources.play_audio(ATTACK_SFX)
    end)

    Field.spawn(poof_start, dest_tile)
  end

  local forward_step = action:create_step()
  forward_step.on_update_func = function()
    if character:is_moving() then
      return
    end

    -- try to attack an enemy
    local same_col_enemy = false
    local current_x = character:current_tile():x()

    Field.find_characters(function(entity)
      if
          entity:hittable() and
          not character:is_team(entity:team()) and
          character:id() ~= entity:id() and
          entity:current_tile():x() == current_x
      then
        same_col_enemy = true
      end
      return false
    end)

    if same_col_enemy then
      forward_step:complete_step()
    end

    -- try to move forward
    local tile_ahead = get_attack_movement(character, character:facing())

    if not tile_ahead or character:is_team(tile_ahead:team()) then
      forward_step:complete_step()
      return
    end

    character:slide(tile_ahead, data.attack_slide_time)
    target_tile = tile_ahead
  end

  local vertical_direction = Direction.Up
  local resolve_vertical_step = action:create_step()
  resolve_vertical_step.on_update_func = function()
    if not get_attack_movement(character, vertical_direction) then
      vertical_direction = Direction.reverse(vertical_direction)
    end
    resolve_vertical_step:complete_step()
  end

  local vertical_step = action:create_step()
  vertical_step.on_update_func = function()
    if character:is_moving() then
      return
    end

    local tile_ahead = get_attack_movement(character, vertical_direction)

    if tile_ahead then
      character:slide(tile_ahead, data.attack_slide_time)
      target_tile = tile_ahead
    else
      vertical_step:complete_step()
    end
  end

  local reverse_step = action:create_step()
  reverse_step.on_update_func = function()
    if character:current_tile():team() == character:team() then
      reverse_step:complete_step()
      return
    end

    if character:is_moving() then
      return
    end

    local tile_ahead = get_attack_movement(character, character:facing_away())

    if tile_ahead then
      character:slide(tile_ahead, data.attack_slide_time)
      target_tile = tile_ahead
    else
      reverse_step:complete_step()
    end
  end

  action.on_execute_func = function()
    character:set_counterable(true)

    animation:on_frame(2, setup_warp)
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

    character:remove_aux_prop(drag_immunity)

    if not warped then
      return
    end

    character:queue_action(create_warp_home_action(character, original_tile))
  end

  return action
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

---@param entity Entity
---@param horizontal boolean
local function resolve_movement_tiles(entity, horizontal)
  ---@type Tile[]
  local tiles = {}

  local function try_add_tile(direction)
    local tile = entity:get_tile(direction, 1)
    if entity:can_move_to(tile) then
      tiles[#tiles + 1] = tile
    end
  end

  if horizontal then
    try_add_tile(Direction.Left)
    try_add_tile(Direction.Right)
  else
    try_add_tile(Direction.Up)
    try_add_tile(Direction.Down)
  end

  return tiles
end

---@param character Entity
---@param data _BattleNetwork5.Whirly.Data
return function(character, data)
  character:set_texture(TEXTURE)
  character:load_animation(ANIM_PATH)
  character:set_height(44)
  character:set_element(Element.Aqua)

  character:ignore_hole_tiles()
  character:ignore_negative_tile_effects()
  character:add_aux_prop(StandardEnemyAux.new())

  local animation = character:animation()

  character.on_idle_func = function()
    if not character:deleted() and not character:has_actions() then
      animation:set_state("IDLE")
      animation:set_playback(Playback.Loop)
    end
  end
  character:set_idle()

  local reserved_exclude_list = { character:id() }
  character.on_spawn_func = function()
    local spell = spawn_contact_spell(
      character,
      HitProps.new(
        data.attack,
        Hit.Flinch | Hit.Flash | Hit.PierceGuard,
        Element.Aqua,
        character:context()
      )
    )
    reserved_exclude_list[#reserved_exclude_list + 1] = spell:id()
  end

  local movements = 0
  local move_horizontal = true

  ---@type Tile?
  local extra_reservation
  local last_tile

  character.on_update_func = function()
    if last_tile and last_tile ~= character:current_tile() then
      if last_tile:state() == TileState.Cracked then
        last_tile:set_state(TileState.Broken)
      end
    end

    last_tile = character:current_tile()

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

    if movements >= 4 then
      character:queue_action(create_attack_action(character, data, reserved_exclude_list))
      movements = 0
      return
    end

    -- try moving
    local movement_tiles = resolve_movement_tiles(character, move_horizontal)

    if #movement_tiles == 0 then
      move_horizontal = not move_horizontal
      movement_tiles = resolve_movement_tiles(character, move_horizontal)
    end

    if #movement_tiles == 0 then
      return
    end

    local tile = movement_tiles[math.random(#movement_tiles)]

    character:slide(tile, data.slide_time)
    move_horizontal = not move_horizontal
    movements = movements + 1

    tile:reserve_for(character)
    extra_reservation = tile
  end
end
