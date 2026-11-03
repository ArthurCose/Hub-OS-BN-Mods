---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local ANCHOR_TEXTURE = bn_assets.load_texture("side_bubble.png")
local ANCHOR_ANIM_PATH = bn_assets.fetch_animation_path("side_bubble.animation")
local SPAWN_SFX = bn_assets.load_audio("side_bubble.ogg")
local POP_SFX = bn_assets.load_audio("bubble_pop.ogg")

local FRAME_DATA = { { 1, 1 }, { 2, 2 }, { 3, 2 }, { 4, 16 } }

---@param self Entity
---@param other Entity
local on_attack_callback = function(self, other)
  self:erase()

  local particle = bn_assets.HitParticle.new("AQUA")

  local offset = other:movement_offset()

  particle:set_offset(
    offset.x + math.random(-16, 16),
    offset.y + math.random(-16, 16)
  )

  Field.spawn(particle, self:current_tile())
end

---@param user Entity
---@param hit_props HitProps
---@param spawn_tile Tile?
---@param v_direction Direction
local function spawn_anchor(user, hit_props, spawn_tile, v_direction)
  if not spawn_tile then
    return
  end

  local anchor = Obstacle.new(user:team())
  anchor:set_health(1)
  anchor:set_facing(user:facing())
  anchor:set_height(32)
  anchor:set_hit_props(hit_props)
  anchor:ignore_negative_tile_effects(true)
  anchor:ignore_hole_tiles(true)
  anchor:enable_sharing_tile()

  anchor:add_aux_prop(AuxProp.new():declare_immunity(~0))

  anchor.can_move_to_func = function()
    return true
  end

  anchor:set_texture(ANCHOR_TEXTURE)

  local animation = anchor:animation()
  animation:load(ANCHOR_ANIM_PATH)
  animation:set_state("SPAWN")
  animation:on_complete(function()
    animation:set_state("DEFAULT")
    animation:set_playback(Playback.Loop)
  end)

  anchor.on_delete_func = function()
    Resources.play_audio(POP_SFX)

    -- lock position
    local movement_offset = anchor:movement_offset()
    anchor:cancel_movement()
    anchor:set_movement_offset(0, 0)
    anchor:set_offset(movement_offset.x, movement_offset.y)

    -- spawn inner anchor
    local inner_anchor = Spell.new(anchor:team())
    inner_anchor:set_facing(anchor:facing())
    inner_anchor:set_texture(ANCHOR_TEXTURE)

    local inner_animation = inner_anchor:animation()
    inner_animation:load(ANCHOR_ANIM_PATH)
    inner_animation:set_state("POPPED")

    Field.spawn(inner_anchor, anchor:current_tile())

    -- despawn anim for the bubbled anchor
    animation:set_state("POP")
    animation:on_complete(function()
      anchor:erase()

      -- launch
      inner_anchor:set_tile_highlight(Highlight.Solid)

      inner_anchor.on_update_func = function()
        inner_anchor:attack_tile()

        if inner_anchor:is_moving() then
          return
        end

        local next_tile = inner_anchor:get_tile(inner_anchor:facing(), 1)

        if not next_tile then
          inner_anchor:delete()
          return
        end

        inner_anchor:slide(next_tile, 11)
      end

      inner_anchor.on_attack_func = on_attack_callback
    end)
  end

  local movement_delay = 16
  anchor.on_update_func = function()
    anchor:attack_tile()

    if anchor:is_moving() then
      return
    elseif movement_delay > 0 then
      movement_delay = movement_delay - 1
      return
    end

    local wall = anchor:get_tile(v_direction, 1)

    if not wall or wall:is_edge() then
      v_direction = Direction.reverse(v_direction)
    end

    local movement_direction = Direction.join(anchor:facing(), v_direction)
    local next_tile = anchor:get_tile(movement_direction, 1)

    if not next_tile then
      anchor:erase()
      return
    end

    anchor:slide(next_tile, 32)
  end

  anchor.on_attack_func = on_attack_callback

  Field.spawn(anchor, spawn_tile)
end

---@param user Entity
function card_init(user, props)
  local action = Action.new(user, "CHARACTER_SHOOT")
  action:override_animation_frames(FRAME_DATA)

  local buster = action:create_attachment("BUSTER")
  local buster_sprite = buster:sprite()
  buster_sprite:set_texture(user:texture())
  buster_sprite:set_palette(user:palette())
  buster_sprite:use_root_shader()
  buster_sprite:set_layer(-1)

  local buster_anim = buster:animation()
  buster_anim:copy_from(user:animation())
  buster_anim:set_state("BUSTER", FRAME_DATA)

  action.on_execute_func = function()
    local center_tile = user:get_tile(user:facing(), 1)

    if not center_tile then
      return
    end

    local up_tile = center_tile:get_tile(Direction.Up, 1)
    local down_tile = center_tile:get_tile(Direction.Down, 1)

    local hit_props = HitProps.from_card(props, user:context())

    if up_tile and not up_tile:is_edge() then
      spawn_anchor(user, hit_props, up_tile, Direction.Down)
    else
      spawn_anchor(user, hit_props, center_tile, Direction.Down)
    end

    if down_tile and not down_tile:is_edge() then
      spawn_anchor(user, hit_props, down_tile, Direction.Up)
    else
      spawn_anchor(user, hit_props, center_tile, Direction.Up)
    end

    Resources.play_audio(SPAWN_SFX)
  end

  return action
end
