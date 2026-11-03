---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local PULSAR_TEXTURE = bn_assets.load_texture("pulsar.png")
local PULSAR_ANIM_PATH = bn_assets.fetch_animation_path("pulsar.animation")
local PULSAR_BOUNCE_TEXTURE = bn_assets.load_texture("pulsar_bounce.png")
local PULSAR_BOUNCE_ANIM_PATH = bn_assets.fetch_animation_path("pulsar_bounce.animation")

local PULSAR_SFX = bn_assets.load_audio("sonar.ogg")
local PULSAR_BOUNCE_SFX = bn_assets.load_audio("elecpulse.ogg")

local FRAME_DATA = { { 1, 1 }, { 2, 2 }, { 3, 2 }, { 4, 5 } }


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
  local spell = Spell.new(team)
  spell:set_hit_props(hit_props)

  local delay = 10

  spell.on_update_func = function()
    if delay > 0 then
      delay = delay - 1
      return
    end

    Resources.play_audio(PULSAR_BOUNCE_SFX)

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
  end

  Field.spawn(spell, tile)
end

---@param user Entity
---@param hit_props HitProps
local function spawn_pulsar(user, hit_props)
  Resources.play_audio(PULSAR_SFX)

  local spawn_tile = user:get_tile(user:facing(), 1)

  if not spawn_tile then
    return
  end

  local spell = Spell.new(user:team())
  spell:set_facing(user:facing())
  spell:set_texture(PULSAR_TEXTURE)
  spell:set_elevation(25)
  spell:set_hit_props(hit_props)

  local animation = spell:animation()
  animation:load(PULSAR_ANIM_PATH)
  animation:set_state("DEFAULT")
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

  spell.on_collision_func = function(self, other)
    spell:delete()

    if Obstacle.from(other) then
      hit_props.flags = hit_props.flags | Hit.Paralyze
      spawn_pulsar_bounce(spell:team(), hit_props, other:current_tile())
    end
  end

  Field.spawn(spell, spawn_tile)
end

---@param user Entity
function card_init(user, props)
  local action = Action.new(user, "CHARACTER_SHOOT")
  action:override_animation_frames(FRAME_DATA)
  action:set_lockout(ActionLockout.new_async(20))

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
    local hit_props = HitProps.from_card(props, user:context())

    spawn_pulsar(user, hit_props)
  end

  return action
end
