---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local CAPE_TEXTURE = Resources.load_texture("../cape.png")
local CAPE_ANIM_PATH = _folder_path .. "../cape.animation"

local SLASH_TEXTURE = Resources.load_texture("slash.png")
local SLASH_ANIM_PATH = _folder_path .. "slash.animation"

local SLASH_SFX = bn_assets.load_audio("feather.ogg")

local FRAME_DATA = { { 1, 5 }, { 2, 2 }, { 3, 5 } }

---@param user Entity
---@param state string
---@param tile Tile
---@param delay number
---@param color Color
local function create_ghost(user, state, tile, delay, color)
  local ghost = Artifact.new()
  local sprite = ghost:sprite()
  sprite:set_texture(user:texture())

  local animation = ghost:animation()
  animation:copy_from(user:animation())
  animation:set_state(state)

  local cape = ghost:create_sync_node()
  cape:sprite():set_texture(CAPE_TEXTURE)
  cape:sprite():use_parent_shader()
  cape:animation():load(CAPE_ANIM_PATH)

  local time = 0
  ghost.on_update_func = function()
    if TurnGauge.frozen() then
      return
    end

    sprite:set_visible((time // 2) % 2 == 0)
    sprite:set_color(color)

    time = time + 1

    if time == delay then
      ghost:slide(tile, 9)
    end
  end

  return ghost
end

---@param action Action
---@param point string
---@param state string
---@param frame_data? [number, number][]
local function create_attachment(action, point, state, frame_data)
  local attachment = action:create_attachment(point)

  local attachment_sprite = attachment:sprite()
  attachment_sprite:set_texture(SLASH_TEXTURE)
  attachment_sprite:use_parent_shader(true)

  local attachment_animation = attachment:animation()
  attachment_animation:load(SLASH_ANIM_PATH)
  attachment_animation:set_state(state, frame_data)

  return attachment
end

---@param action Action
---@param state string
---@param tile_callback fun(): Tile?
local function create_movement_step(action, state, tile_callback)
  local entity = action:owner()

  local ghosts = {}

  local movement_step = action:create_step()
  movement_step.on_update_func = function()
    local tile = tile_callback()

    if not tile or not entity:can_move_to(tile) or tile == entity:current_tile() then
      movement_step:complete_step()
      return
    end

    ghosts[#ghosts + 1] = create_ghost(entity, state, tile, 3, Color.new(50, 25, 75))
    ghosts[#ghosts + 1] = create_ghost(entity, state, tile, 6, Color.new(75, 75, 75))
    ghosts[#ghosts + 1] = create_ghost(entity, state, tile, 12, Color.new(100, 100, 100))

    for i, ghost in ipairs(ghosts) do
      ghost:sprite():set_layer(i)
      ghost:set_facing(entity:facing())
      Field.spawn(ghost, entity:current_tile())
    end

    ghosts[1].on_spawn_func = function()
      entity:hide()
      entity:enable_hitbox(false)
    end

    entity:slide(tile, 9)

    movement_step.on_update_func = function()
      if not entity:is_moving() then
        movement_step:complete_step()

        entity:reveal()
        entity:enable_hitbox(true)
      end
    end
  end

  return function()
    entity:reveal()
    entity:enable_hitbox(true)

    for _, ghost in ipairs(ghosts) do
      ghost:delete()
    end
  end
end

---@param entity Entity
local function create_spell_base(entity, damage)
  local spell = Spell.new(entity:team())

  spell:set_hit_props(
    HitProps.new(
      damage,
      Hit.Flinch | Hit.Flash,
      Element.None,
      entity:context()
    )
  )

  spell:set_facing(entity:facing())
  spell:set_texture(SLASH_TEXTURE)
  spell:load_animation(SLASH_ANIM_PATH)

  return spell
end

---@param entity Entity
---@param damage number
local function create_long_blade(entity, damage)
  local spell = create_spell_base(entity, damage)

  local animation = spell:animation()
  animation:set_state("LONG_BLADE")
  animation:on_complete(function()
    spell:delete()
  end)

  spell.on_spawn_func = function()
    spell:attack_tile()
    spell:attack_tile(spell:get_tile(spell:facing(), 1))
  end

  return spell
end

---@param entity Entity
---@param damage number
local function create_wide_blade(entity, damage)
  local spell = create_spell_base(entity, damage)

  local animation = spell:animation()
  animation:set_state("WIDE_BLADE")
  animation:on_complete(function()
    spell:delete()
  end)

  spell.on_spawn_func = function()
    spell:attack_tile()
    spell:attack_tile(spell:get_tile(Direction.Up, 1))
    spell:attack_tile(spell:get_tile(Direction.Down, 1))
  end

  return spell
end

---@param action Action
---@param cleanup fun()[]
---@param resolve_tile fun(): Tile?, Tile?
local function add_slash_step(action, cleanup, resolve_tile)
  local entity = action:owner()
  local animation = entity:animation()

  ---@type Tile?
  local target_tile

  cleanup[#cleanup + 1] = create_movement_step(action, "CHARACTER_IDLE", function()
    local dest_tile

    target_tile, dest_tile = resolve_tile()

    return dest_tile
  end)

  local wait_time = 0
  local wait_step = action:create_step()
  wait_step.on_update_func = function()
    if wait_time == 0 then
      if not target_tile then
        wait_step:complete_step()
        return
      end

      entity:set_counterable(true)

      if target_tile:x() < entity:current_tile():x() then
        entity:set_facing(Direction.Left)
      else
        entity:set_facing(Direction.Right)
      end
    end

    wait_time = wait_time + 1

    if wait_time >= 2 then
      wait_step:complete_step()
    end
  end

  -- slash
  local attack_step = action:create_step()
  attack_step.on_update_func = function()
    attack_step.on_update_func = nil

    animation:set_state("SLASH", FRAME_DATA)

    local attachment = create_attachment(action, "HAND", "SLASH_OVERLAY", FRAME_DATA)

    animation:on_frame(2, function()
      entity:set_counterable(false)

      local tile = entity:get_tile(entity:facing(), 1)

      if not tile then
        return
      end

      local blade
      local damage = entity:attack_level() * 20 + 50

      if target_tile and target_tile:y() == entity:current_tile():y() and entity:get_tile(entity:facing(), 3) then
        blade = create_long_blade(entity, damage)
      else
        blade = create_wide_blade(entity, damage)
      end

      Field.spawn(blade, tile)
    end)

    animation:on_complete(function()
      attack_step:complete_step()
      animation:set_state("CHARACTER_IDLE")
      action:remove_attachment(attachment)

      table.remove(cleanup, 1)()
    end)

    Resources.play_audio(SLASH_SFX)
  end
end

local function facing_multiplier(entity)
  if entity:facing() == Direction.Left then
    return -1
  end
  return 1
end

---@param user Entity
---@param entity Entity
---@param relative_direction Direction
---@param target_tiles_and_dests [Tile, Tile][]
---@param prev_tile Tile?
local function add_target_tiles(user, entity, relative_direction, target_tiles_and_dests, prev_tile)
  local directions = { Direction.Up, Direction.None, Direction.Down }

  local user_x = user:current_tile():x()
  local facing_multiplier = facing_multiplier(user)

  for _, direction in ipairs(directions) do
    direction = Direction.join(relative_direction, direction)

    local tile = entity:get_tile(direction, 1)

    if not tile or tile == prev_tile or not user:can_move_to(tile) then
      goto continue
    end

    local distance_ahead = (tile:x() - user_x) * facing_multiplier

    if distance_ahead >= 0 then
      target_tiles_and_dests[#target_tiles_and_dests + 1] = {
        entity:current_tile(),
        tile
      }
    end

    ::continue::
  end
end

---@param user Entity
return function(user)
  local action = Action.new(user)
  action:set_lockout(ActionLockout.new_sequence())
  action:allow_auto_tile_reservation(false)

  ---@type Tile?
  local reserved_tile
  local original_facing
  local cleanup = {}

  local prev_tile

  local function random_slash_tile_resolver()
    local dest_tiles = {}

    local user_y = user:current_tile():y()

    Field.find_characters(function(c)
      if user:is_team(c) or not c:hittable() or c:current_tile():y() ~= user_y then
        return false
      end

      add_target_tiles(user, c, c:facing(), dest_tiles, prev_tile)

      -- avoid attacking from behind on the first slash
      if prev_tile then
        add_target_tiles(user, c, c:facing_away(), dest_tiles, prev_tile)
      end

      return false
    end)

    if #dest_tiles == 0 then
      return nil
    end

    local target_tile, dest_tile = table.unpack(dest_tiles[math.random(#dest_tiles)])

    prev_tile = dest_tile

    return target_tile, dest_tile
  end

  action.on_execute_func = function()
    reserved_tile = user:current_tile()
    reserved_tile:reserve_for(user)

    original_facing = user:facing()

    add_slash_step(action, cleanup, random_slash_tile_resolver)
    -- add_slash_step(action, cleanup, random_slash_tile_resolver)
    -- add_slash_step(action, cleanup, random_slash_tile_resolver)

    cleanup[#cleanup + 1] = create_movement_step(action, "CHARACTER_IDLE", function()
      -- return
      action.can_move_to_func = nil
      return reserved_tile
    end)
  end

  action.on_action_end_func = function()
    if reserved_tile then
      reserved_tile:add_entity(user)
      reserved_tile:remove_reservation_for(user)
    end

    if original_facing then
      user:set_facing(original_facing)
    end

    for _, callback in ipairs(cleanup) do
      callback()
    end

    user:set_counterable(false)
  end

  action.can_move_to_func = function(tile)
    if tile == user:current_tile() then
      return true
    end

    return (tile:is_walkable() or user:ignoring_hole_tiles()) and not tile:is_edge() and tile:is_shareable()
  end

  return action
end
