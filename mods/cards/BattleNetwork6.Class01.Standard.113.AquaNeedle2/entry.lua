local bn_assets = require("BattleNetwork.Assets")

local AUDIO = bn_assets.load_audio("physical_projectile.ogg")
local PANEL_IMPACT_AUDIO = Resources.load_audio("needle_land.ogg")

local TEXTURE = Resources.load_texture("puffy_needle.png")
local ANIM_PATH = bn_assets.fetch_animation_path("puffy_needle.animation")

local HIT_EFFECT_TEXTURE = bn_assets.load_texture("bn6_hit_effects.png")
local HIT_EFFECT_ANIMATION_PATH = bn_assets.fetch_animation_path("bn6_hit_effects.animation")

local function create_needle(player, props, context)
  local needle = Spell.new(player:team())

  needle:set_tile_highlight(Highlight.Flash)
  needle:set_facing(player:facing())

  needle:set_hit_props(HitProps.from_card(props, player:context(), Drag.None))

  needle:set_texture(TEXTURE)

  local anim = needle:animation()
  anim:load(ANIM_PATH)
  anim:set_state("4")
  needle:sprite():set_layer(-2)

  local vel_x = 14
  local vel_y = 14

  if player:facing() == Direction.Left then
    vel_x = -vel_x
  end

  needle:set_offset(-vel_x * 8, -vel_y * 8)

  needle.on_update_func = function(self)
    local offset = self:offset()
    if offset.y < 0 then
      self:set_offset(offset.x + vel_x, offset.y + vel_y)
      return
    end

    local tile = self:current_tile()

    if tile:is_walkable() then
      self:attack_tile()
      Resources.play_audio(PANEL_IMPACT_AUDIO)
    end

    self:erase()
  end

  needle.on_collision_func = function(_, entity)
    -- spawn hit artifact
    local artifact = Artifact.new()
    artifact:set_texture(HIT_EFFECT_TEXTURE)

    local animation = artifact:animation()
    animation:load(HIT_EFFECT_ANIMATION_PATH)
    animation:set_state("AQUA")
    animation:on_complete(function()
      artifact:erase()
    end)

    local x = math.random(-0.5, 0.5) * Tile:width()
    local y = math.random(Tile:height() * 2.0)
    artifact:set_offset(x, -y)

    Field.spawn(artifact, entity:current_tile())
  end

  return needle
end

function card_init(player, props)
  local action = Action.new(player, "CHARACTER_SWING_HAND")

  action:set_lockout(ActionLockout.new_async(20))

  action.on_execute_func = function(self, user)
    local context = player:context()

    create_needle_component(player, props, context)
  end

  return action
end

function create_needle_component(player, props, context)
  if not player or player and player:deleted() then return end

  local needle_component = player:create_component(Lifetime.ActiveBattle)
  local count = 3

  local initial_cooldown = 0
  local attack_cooldown = 8

  local stored_team = player:team()
  local enemy_filter = function(character)
    return character:team() ~= stored_team
  end

  needle_component.on_update_func = function(self)
    if player:deleted() then return end

    if count == 0 then
      self:eject()
      return
    end

    if initial_cooldown > 0 then
      initial_cooldown = initial_cooldown - 1
      return
    end

    attack_cooldown = attack_cooldown - 1

    if attack_cooldown == 0 then
      local target_list = Field.find_nearest_characters(player, enemy_filter)

      if #target_list == 0 then
        return
      end

      count = count - 1
      attack_cooldown = 8

      Resources.play_audio(AUDIO)

      Field.spawn(create_needle(player, props, context), target_list[1]:current_tile())
    end
  end
end
