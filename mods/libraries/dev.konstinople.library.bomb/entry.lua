---@type dev.konstinople.library.field_math
local FieldMath = require("dev.konstinople.library.field_math")

local DEFAULT_FRAME_DATA = { { 1, 5 }, { 2, 4 }, { 3, 3 }, { 4, 5 }, { 5, 4 } }
local DEFAULT_AIR_DURATION = 40
local DEFAULT_PEAK = 60

---@class dev.konstinople.library.bomb.Bomb
---@field target_tile_func fun(user: Entity): Tile?
---@field relative_target_func fun(user: Entity): number, number Automatically flips the returned x value to match facing direction
---@field swap_bomb_func fun(action: Action): Entity Called when the bomb is released from the owner's hand, this entity will be passed to the callback in bomb:create_action()
local Bomb = {}
Bomb.__index = Bomb

function Bomb:set_execute_sfx(audio)
  self._execute_sfx = audio
end

--- Specifies a bomb texture that must be used.
function Bomb:set_bomb_texture(texture)
  self._bomb_texture = texture
end

function Bomb:set_bomb_shadow(texture)
  self._shadow_texture = texture
end

function Bomb:set_bomb_palette(texture)
  self._bomb_palette = texture
end

--- Specifies a bomb animation that must be used.
---@param animation_path string
function Bomb:set_bomb_animation_path(animation_path)
  self._bomb_animation_path = animation_path
end

--- Specifies a bomb animation that must be used.
---@param animation_state string
function Bomb:set_bomb_animation_state(animation_state)
  self._bomb_animation_state = animation_state
end

--- Specifies a bomb animation that must be used.
---@param animation_state string
function Bomb:set_bomb_held_animation_state(animation_state)
  self._bomb_held_animation_state = animation_state
end

--- How long should this bomb be in the air after being released from hand
---@param duration number
function Bomb:set_air_duration(duration)
  self._bomb_air_duration = duration
end

function Bomb:set_peak_elevation(peak)
  self._bomb_peak = peak
end

---@return [number, number][]
function Bomb:frame_data()
  return self._user_frame_data
end

--- [frame_number, duration][]
--- Used for custom timing. Not required, as a default timing is provided.
function Bomb:set_frame_data(frame_data)
  self._user_frame_data = frame_data
end

--- Sets target_tile_func
function Bomb:enable_seeking()
  ---@param user Entity
  self.target_tile_func = function(user)
    local direction = user:facing()
    local x = user:current_tile():x()

    local position_comparison_func

    if direction == Direction.Right then
      position_comparison_func = function(other_x)
        return other_x > x
      end
    else
      position_comparison_func = function(other_x)
        return other_x < x
      end
    end

    local team = user:team()
    local enemies = Field.find_nearest_characters(user, function(character)
      return character:team() ~= team and position_comparison_func(character:current_tile():x())
    end)

    if enemies[1] then
      return enemies[1]:current_tile()
    end

    if user:facing() == Direction.Right then
      return Field.tile_at(Field.width() - 1, Field.height() // 2)
    end

    return Field.tile_at(0, Field.height() // 2)
  end
end

---@param self dev.konstinople.library.bomb.Bomb
local function create_bomb(self)
  local bomb = Spell.new()

  local bomb_sprite = bomb:sprite()
  bomb_sprite:set_texture(self._bomb_texture)
  bomb_sprite:set_layer(-1)

  local bomb_anim = bomb:animation()
  bomb_anim:load(self._bomb_animation_path)
  bomb_anim:set_state(self._bomb_held_animation_state or self._bomb_animation_state or "DEFAULT")
  bomb_anim:set_playback(Playback.Loop)

  if self._bomb_palette then
    bomb_sprite:set_palette(self._bomb_palette)
  end

  return bomb
end

local function ease_in(progress)
  return progress ^ 2.5
end

local function ease_out(progress)
  return 2.0 * progress - progress ^ 1.7
end

---@param self dev.konstinople.library.bomb.Bomb
---@param user Entity
---@param bomb Entity
---@param bomb_swapped boolean
---@param release_x number
---@param release_y number
---@param spell_callback fun(tile?: Tile, bomb: Entity)
local function play_standard_animation(self, user, bomb, bomb_swapped, release_x, release_y, spell_callback)
  local air_duration = self._bomb_air_duration or DEFAULT_AIR_DURATION
  local peak = -(self._bomb_peak or DEFAULT_PEAK)

  local rise_duration = 12 / 40 * air_duration
  local fall_duration = 28 / 40 * air_duration

  local time = 0
  local start_x, start_y = FieldMath.local_to_global(user:current_tile(), 0, 0)
  local rel_dest_x, rel_dest_y = 3, 0
  local elevation = release_y - math.abs(release_x) * 0.5
  local facing_direction = user:facing()

  if self.relative_target_func then
    rel_dest_x, rel_dest_y = self.relative_target_func(user)
  end

  rel_dest_x = rel_dest_x * Tile:width()
  rel_dest_y = rel_dest_y * Tile:height()

  if facing_direction == Direction.Left then
    -- flip animation direction based on the user's facing direction
    rel_dest_x = -rel_dest_x
  end

  local component

  ---@param progress number
  local resolve_global_offset = function(progress)
    return
        start_x + rel_dest_x * progress,
        start_y + rel_dest_y * progress
  end

  ---@param progress number
  local update_tile = function(progress)
    local x, y = resolve_global_offset(progress)
    local tile = FieldMath.global_to_tile_clamped(x, y)
    local offset_x, offset_y = FieldMath.global_to_relative(tile, x, y)

    tile:add_entity(bomb)
    bomb:set_offset(offset_x, offset_y)
  end

  local fall_func = function()
    time = time + 1

    local fall_progress = (time - rise_duration) / fall_duration
    elevation = peak - peak * ease_in(fall_progress)

    local progress = time / air_duration
    update_tile(progress)

    bomb:set_elevation(-elevation)

    if progress < 1 then
      return
    end

    local global_x, global_y = resolve_global_offset(progress)
    local target_tile = FieldMath.global_to_tile(global_x, global_y)

    if bomb_swapped then
      component:eject()
      bomb:set_elevation(0)

      if target_tile then
        bomb:set_offset(0, 0)
        target_tile:add_entity(bomb)

        if Living.from(bomb) then
          target_tile:reserve_for(bomb)
        end
      end
    else
      bomb:erase()
    end

    spell_callback(target_tile, bomb)
  end

  local rise_func = function()
    time = time + 1

    local rise_progress = time / rise_duration
    elevation = ease_out(rise_progress) * (peak - release_y) + release_y

    local progress = time / air_duration
    update_tile(progress)

    bomb:set_elevation(-elevation)

    if rise_progress >= 1 then
      -- swap update func
      component.on_update_func = fall_func
    end
  end

  component = bomb:create_component(Lifetime.Local)
  component.on_update_func = rise_func
  rise_func()
end

---@param self dev.konstinople.library.bomb.Bomb
---@param bomb Entity
---@param target_tile Tile
---@param bomb_swapped boolean
---@param release_x number
---@param release_y number
---@param spell_callback fun(tile?: Tile, bomb_entity: Entity)
local function play_seeking_animation(self, bomb, bomb_swapped, target_tile, release_x, release_y, spell_callback)
  local air_duration = self._bomb_air_duration or DEFAULT_AIR_DURATION
  local peak = self._bomb_peak or DEFAULT_PEAK

  local y = release_y - math.abs(release_x) * 0.5

  local i = 0

  local function update_offset()
    local progress = i / air_duration
    bomb:set_elevation(y * progress - y)
  end

  local component = bomb:create_component(Lifetime.Local)
  component.on_update_func = function()
    i = i + 1
    update_offset()

    if bomb:is_moving() then
      bomb:current_tile():remove_reservation_for(bomb)
      return
    end

    if bomb_swapped then
      component:eject()
      bomb:set_elevation(0)

      if target_tile then
        bomb:set_offset(0, 0)

        if Living.from(bomb) then
          target_tile:reserve_for(bomb)
        end
      end
    else
      bomb:erase()
    end

    spell_callback(target_tile, bomb)
  end

  bomb:jump(target_tile, peak, air_duration)
  update_offset()
end

---@param user Entity
---@param spell_callback fun(tile?: Tile, bomb: Entity)
function Bomb:create_action(user, spell_callback)
  local action = Action.new(user, "CHARACTER_THROW")
  action:set_lockout(ActionLockout.new_animation())
  action:override_animation_frames(self._user_frame_data)

  local synced_frames = 0

  for i = 1, 2 do
    local value = self._user_frame_data[i]
    synced_frames = synced_frames + value[2]
  end

  synced_frames = synced_frames - 1

  action.on_execute_func = function()
    if self._execute_sfx then
      Resources.play_audio(self._execute_sfx)
    end

    user:set_counterable(true)
  end

  local i = 0

  action.on_update_func = function()
    i = i + 1

    if i == synced_frames then
      user:set_counterable(false)
    end
  end

  action.on_action_end_func = function()
    user:set_counterable(false)
  end

  self:add_to_bomb_action(action, spell_callback)

  return action
end

---@param action Action
---@param spell_callback fun(tile?: Tile, bomb_entity: Entity)
function Bomb:add_to_bomb_action(action, spell_callback)
  local user = action:owner()
  local synced_frames = 0

  for i = 1, 2 do
    local value = self._user_frame_data[i]
    synced_frames = synced_frames + value[2]
  end

  synced_frames = synced_frames - 1

  action:on_execute(function()
    user:set_counterable(true)

    -- create and spawn bomb
    local bomb = create_bomb(self)
    bomb:set_facing(user:facing())
    Field.spawn(bomb, user:current_tile())

    -- sync bomb position to hand
    local user_anim = user:animation()
    local user_sprite = user:sprite()

    local i = 0
    local held_x = 0
    local held_y = 0

    bomb.on_update_func = function()
      i = i + 1
    end

    local cancelled, component

    local sync_func = function()
      if cancelled then
        bomb:erase()
        return
      end

      if i == synced_frames then
        -- release the bomb and play the animation
        if self.swap_bomb_func then
          -- swap the bomb
          local new_bomb = self.swap_bomb_func(action)
          Field.spawn(new_bomb, bomb:current_tile())
          bomb:erase()
          bomb = new_bomb
        else
          -- reset the bomb
          component:eject()
          bomb:set_offset(0, 0)

          -- create shadow
          if self._shadow_texture then
            bomb:set_shadow(self._shadow_texture)
          end
        end

        local target_tile = self.target_tile_func and self.target_tile_func(user)
        local bomb_swapped = self.swap_bomb_func ~= nil

        if target_tile then
          play_seeking_animation(self, bomb, bomb_swapped, target_tile, held_x, held_y, spell_callback)
        else
          play_standard_animation(self, user, bomb, bomb_swapped, held_x, held_y, spell_callback)
        end

        -- update animation
        if self._bomb_held_animation_state then
          local bomb_anim = bomb:animation()
          bomb_anim:set_state(self._bomb_animation_state or "DEFAULT")
          bomb_anim:set_playback(Playback.Loop)
        end

        return
      end

      if user:deleted() then
        bomb:erase()
        return
      end

      local user_offset = user_sprite:offset()
      local user_movement_offset = user:movement_offset()
      local point = user_anim:get_point("HAND")
      local user_origin = user_sprite:origin()

      local scale = user_sprite:scale()

      if user:facing() ~= Direction.Right then
        scale.x = -scale.x
      end

      held_x = user_offset.x + user_movement_offset.x + (point.x - user_origin.x) * scale.x
      held_y = user_offset.y + user_movement_offset.y + (point.y - user_origin.y) * scale.y

      bomb:set_offset(held_x, held_y)
    end

    component = bomb:create_component(Lifetime.Scene)
    component.on_update_func = sync_func

    action:on_end(function()
      cancelled = true
    end)
  end)
end

---@class BombLib
local BombLib = {}

---@alias dev.konstinople.library.bomb BombLib

---@return dev.konstinople.library.bomb.Bomb
function BombLib.new_bomb()
  local bomb = {}
  setmetatable(bomb, Bomb)

  bomb:set_frame_data(DEFAULT_FRAME_DATA)

  return bomb
end

return BombLib
