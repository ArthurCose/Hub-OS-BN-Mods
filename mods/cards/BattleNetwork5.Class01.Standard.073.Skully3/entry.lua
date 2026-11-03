---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.sword
local SwordLib = require("dev.konstinople.library.sword")

local sword = SwordLib.new_sword()
sword:use_hand()

local TEXTURE = Resources.load_texture("skully_bone.png")
local ANIM_PATH = "skully_bone.animation"

local SHADOW_TEXTURE = Resources.load_texture("shadow.png")

local SFX = bn_assets.load_audio("antidmg.ogg")

---@param team Team
---@param tile Tile
local function tile_contains_enemies(team, tile)
  local contains_enemies = false

  tile:find_characters(function(entity)
    local is_enemy = entity:team() ~= team or entity:team() == Team.Other

    if is_enemy and entity:hittable() then
      contains_enemies = true
    end

    return false
  end)

  return contains_enemies
end

---@param team Team
---@param tile Tile
---@param facing Direction
local function resolve_next_tile(team, tile, facing)
  local above = tile:get_tile(Direction.Up, 1)

  if above and tile_contains_enemies(team, above) then
    return above
  end

  local below = tile:get_tile(Direction.Down, 1)

  if below and tile_contains_enemies(team, below) then
    return below
  end

  return tile:get_tile(facing, 1)
end

---@param team Team
---@param facing Direction
---@param hit_props HitProps,
---@param tile Tile?
---@param remaining number
local function spawn_bone(team, facing, hit_props, tile, remaining)
  if not tile then return end

  local spell = Spell.new(team)
  spell:set_facing(facing)
  spell:set_texture(TEXTURE)
  spell:set_shadow(SHADOW_TEXTURE)
  spell:set_elevation(24)

  spell:set_hit_props(hit_props)

  local animation = spell:animation()
  animation:load(ANIM_PATH)
  animation:set_state("DEFAULT")
  animation:set_playback(Playback.Loop)

  local loops = 0
  animation:on_frame(4, function()
    loops = loops + 1

    if loops == 2 and remaining > 0 then
      local next_tile = resolve_next_tile(team, tile, facing)

      if next_tile then
        spawn_bone(team, facing, hit_props, next_tile, remaining - 1)
      end
    elseif loops == 4 then
      spell:delete()
    end
  end)

  spell.on_update_func = function()
    spell:attack_tile()
  end

  Field.spawn(spell, tile)
end

function card_init(user, props)
  local hit_props = HitProps.from_card(props, user:context())

  return sword:create_action(user, function()
    spawn_bone(
      user:team(),
      user:facing(),
      hit_props,
      user:get_tile(user:facing(), 1),
      2
    )

    Resources.play_audio(SFX)
  end)
end
