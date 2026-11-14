---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local ELEC_REEL_TEXTURE = bn_assets.load_texture("elec_reel.png")
local ELEC_REEL_ANIM_PATH = bn_assets.fetch_animation_path("elec_reel.animation")
local BUSTER_TEXTURE = bn_assets.load_texture("elec_reel_buster.png")
local BUSTER_ANIM_PATH = bn_assets.fetch_animation_path("elec_reel_buster.animation")

local SFX = bn_assets.load_audio("thunder.ogg")

local FRAME_DATA = { { 1, 20 } }

---@param team Team
---@param tile Tile
local function tile_contains_enemies(team, tile)
  local contains_enemies = false

  tile:find_entities(function(entity)
    if not entity:hittable() then
      return false
    end

    if entity:team() ~= team or entity:team() == Team.Other then
      contains_enemies = true
    end

    return false
  end)

  return contains_enemies
end

---@type fun(team: Team, facing: Direction, hit_props: HitProps, tile: Tile, spread_again: boolean, delay: number)
local spawn_spread_spell

---@param team Team
---@param facing Direction
---@param hit_props HitProps
---@param base_tile Tile
---@param spread_direction Direction
---@param spread_again boolean
---@param offset number
local function try_spread_to(team, facing, hit_props, base_tile, spread_direction, spread_again, offset)
  local tile = base_tile:get_tile(spread_direction, 1)

  if not tile or not tile_contains_enemies(team, tile) then
    return
  end

  Resources.play_audio(SFX)

  local spell = Spell.new(team)
  spell:set_facing(facing)
  spell:set_texture(ELEC_REEL_TEXTURE)
  spell:set_elevation(25)
  spell:set_hit_props(hit_props)

  local animation = spell:animation()
  animation:load(ELEC_REEL_ANIM_PATH)

  if spread_direction == Direction.Left or spread_direction == Direction.Right then
    animation:set_state("HORIZONTAL")
    spell:set_offset(offset, 0)
  else
    animation:set_state("VERTICAL")
    spell:set_offset(0, offset)
  end

  animation:set_playback(Playback.Loop)

  local loops = 0
  animation:on_complete(function()
    loops = loops + 1

    if loops == 2 then
      spell:delete()
    end
  end)

  spell.on_update_func = function()
    spell:attack_tile()
  end

  spell.on_attack_func = function(self, entity)
    local particle = bn_assets.HitParticle.new("ELEC")
    particle:set_offset(
      math.random(-24, 24),
      math.random(-entity:height(), 0)
    )
    Field.spawn(particle, spell:current_tile())

    if not spread_again then
      return
    end

    spread_again = false

    spawn_spread_spell(
      spell:team(),
      spell:facing(),
      hit_props,
      spell:current_tile(),
      false,
      6 * 3
    )
  end

  Field.spawn(spell, tile)
end

spawn_spread_spell = function(team, facing, hit_props, tile, spread_again, delay)
  local spell = Spell.new(team)

  local time = 1 -- starting at 1 to account for spawning 1 frame later
  spell.on_update_func = function()
    time = time + 1

    if time < delay then
      return
    end

    spell:delete()

    -- spread to adjacent panels
    try_spread_to(team, facing, hit_props, tile, Direction.Up, spread_again, 8)
    try_spread_to(team, facing, hit_props, tile, Direction.Down, spread_again, 0)
    try_spread_to(team, facing, hit_props, tile, Direction.Left, spread_again, 16)
    try_spread_to(team, facing, hit_props, tile, Direction.Right, spread_again, -16)
  end

  Field.spawn(spell, tile)
end

---@param user Entity
---@param hit_props HitProps
local function spawn_projectile(user, hit_props)
  Resources.play_audio(SFX)

  local spawn_tile = user:get_tile(user:facing(), 1)

  if not spawn_tile then
    return
  end

  local spell = Spell.new(user:team())
  spell:set_facing(user:facing())
  spell:set_texture(ELEC_REEL_TEXTURE)
  spell:set_elevation(25)
  spell:set_hit_props(hit_props)

  local animation = spell:animation()
  animation:load(ELEC_REEL_ANIM_PATH)
  animation:set_state("HORIZONTAL")
  animation:set_playback(Playback.Loop)

  spell.on_update_func = function()
    spell:attack_tile()

    local next_tile = spell:get_tile(spell:facing(), 1)

    if next_tile then
      spell:slide(next_tile, 5)
    else
      spell:delete()
    end
  end

  local can_spread = true

  spell.on_collision_func = function(self, other)
    local movement_offset = spell:movement_offset()

    local particle = bn_assets.HitParticle.new("ELEC")
    particle:set_offset(
      movement_offset.x,
      math.random(-4, 4) - spell:elevation()
    )
    Field.spawn(particle, spell:current_tile())

    spell:delete()

    if not can_spread then
      return
    end

    can_spread = false

    spawn_spread_spell(
      spell:team(),
      spell:facing(),
      hit_props,
      spell:current_tile(),
      true,
      6
    )
  end

  Field.spawn(spell, spawn_tile)
end

---@param user Entity
function card_init(user, props)
  local action = Action.new(user, "CHARACTER_SHOOT")
  action:override_animation_frames(FRAME_DATA)

  local buster = action:create_attachment("BUSTER")
  local buster_sprite = buster:sprite()
  buster_sprite:set_texture(BUSTER_TEXTURE)
  buster_sprite:use_root_shader()
  buster_sprite:set_layer(-1)

  local buster_anim = buster:animation()
  buster_anim:load(BUSTER_ANIM_PATH)
  buster_anim:set_state("SHOOT")
  buster_anim:on_frame(1, function()
    local hit_props = HitProps.from_card(props, user:context())

    spawn_projectile(user, hit_props)
  end)

  return action
end
