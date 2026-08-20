---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local AUDIO = bn_assets.load_audio("physical_projectile.ogg")
local PANEL_IMPACT_AUDIO = Resources.load_audio("needle_land.ogg")

local TEXTURE = Resources.load_texture("puffy_needle.png")
local ANIM_PATH = bn_assets.fetch_animation_path("puffy_needle.animation")

---@param user Entity
---@param hit_props HitProps
local function create_needle(user, hit_props)
  local needle = Spell.new(user:team())
  needle:set_tile_highlight(Highlight.Flash)
  needle:set_facing(user:facing())
  needle:set_hit_props(hit_props)

  needle:set_texture(TEXTURE)

  local anim = needle:animation()
  anim:load(ANIM_PATH)
  anim:set_state("4")
  needle:sprite():set_layer(-2)

  local vel_x = 14
  local vel_y = 14

  if user:facing() == Direction.Left then
    vel_x = -vel_x
  end

  needle:set_offset(-vel_x * 8, -vel_y * 8)

  needle.on_update_func = function()
    local offset = needle:offset()
    if offset.y < 0 then
      needle:set_offset(offset.x + vel_x, offset.y + vel_y)
      return
    end

    local tile = needle:current_tile()

    if tile:is_walkable() then
      needle:attack_tile()
      Resources.play_audio(PANEL_IMPACT_AUDIO)
    end

    needle:erase()
  end

  needle.on_collision_func = function(_, entity)
    -- spawn hit artifact
    local artifact = bn_assets.HitParticle.new("AQUA")

    local x = math.random(-0.5, 0.5) * Tile:width()
    local y = math.random(Tile:height() * 2.0)
    artifact:set_offset(x, -y)

    Field.spawn(artifact, entity:current_tile())
  end

  return needle
end

---@param user Entity
---@param hit_props HitProps
local function create_needle_component(user, hit_props)
  local function resolve_targets()
    return Field.find_nearest_characters(user, function(entity)
      return not entity:is_team(user) and entity:hittable()
    end)
  end

  local target_list = resolve_targets()
  local initial_cooldown = 0
  local attack_cooldown = 8
  local count = 3

  local needle_component = user:create_component(Lifetime.ActiveBattle)
  needle_component.on_update_func = function()
    if count == 0 then
      needle_component:eject()
      return
    end

    if initial_cooldown > 0 then
      initial_cooldown = initial_cooldown - 1
      return
    end

    if attack_cooldown > 0 then
      attack_cooldown = attack_cooldown - 1
      return
    end

    if #target_list == 0 then
      target_list = resolve_targets()

      if #target_list == 0 then
        return
      end
    end

    attack_cooldown = 8

    -- yeah idk either
    local target_i = #target_list - math.max(#target_list - count + 1, 1) + 1
    local target = target_list[target_i]
    count = count - 1

    Resources.play_audio(AUDIO)

    Field.spawn(create_needle(user, hit_props), target:current_tile())
  end
end

function card_init(user, props)
  local action = Action.new(user, "CHARACTER_SWING_HAND")
  action:set_lockout(ActionLockout.new_async(20))

  action.on_execute_func = function()
    local hit_props = HitProps.from_card(props, user:context())
    create_needle_component(user, hit_props)
  end

  return action
end
