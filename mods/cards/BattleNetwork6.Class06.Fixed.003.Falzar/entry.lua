---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local SLASH_TEXTURE = Resources.load_texture("wind_slash.png")
local SLASH_ANIMATION_PATH = "wind_slash.animation"

local TORNADO_TEXTURE = Resources.load_texture("tornado.png")
local TORNADO_ANIMATION_PATH = "tornado.animation"
local TORNADO_SFX = bn_assets.load_audio("tornado.ogg")

---@param user Entity
function card_dynamic_damage(user)
  return 10 + math.min(5, user:attack_level()) * 10
end

local function spawn_wind_slash(tile)
  if not tile then
    return
  end

  local artifact = Artifact.new()
  artifact:set_texture(SLASH_TEXTURE)

  local animation = artifact:animation()
  animation:load(SLASH_ANIMATION_PATH)
  animation:set_state("DEFAULT")
  animation:on_complete(function()
    artifact:erase()
  end)

  Field.spawn(artifact, tile)
end

local function create_spell(team, direction, hit_props)
  local spell = Spell.new(team)
  spell:set_facing(direction)
  spell:set_texture(TORNADO_TEXTURE)
  spell:set_hit_props(hit_props)

  local anim = spell:animation()
  anim:load(TORNADO_ANIMATION_PATH)
  anim:set_state("DEFAULT")

  anim:on_frame(1, function()
    spell:attack_tile()
  end)
  anim:on_frame(7, function()
    spell:attack_tile()
  end)
  anim:on_complete(function()
    anim:set_state("DEFAULT")

    anim:on_frame(5, function()
      spell:attack_tile()
    end)

    anim:on_complete(function()
      spell:delete()
    end)
  end)

  return spell
end

local function facing_multiplier(entity)
  if entity:facing() == Direction.Left then
    return -1
  end
  return 1
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
  local action = Action.new(user, "FUJIN_TORNADO")

  action.on_execute_func = function()
    local hit_props = HitProps.from_card(props, user:context())

    local x = user:current_tile():x()
    local direction_multiplier = facing_multiplier(user)
    local tornado_filter = function(e)
      local tile = e:current_tile()
      if e:is_team(user) or not e:hittable() or (tile:x() - x) * direction_multiplier < 0 then
        return false
      end

      local spell = create_spell(user:team(), user:facing(), hit_props)
      Field.spawn(spell, tile)
      Resources.play_audio(TORNADO_SFX)

      return false
    end

    Field.find_characters(tornado_filter)
    Field.find_obstacles(tornado_filter)

    spawn_wind_slash(user:get_tile(user:facing(), 1))
  end

  return action
end
