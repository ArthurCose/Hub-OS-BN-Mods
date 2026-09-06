---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.bomb
local BombLib = require("dev.konstinople.library.bomb")

local LIFETIME = 6 * 60
local FLICKER_DURATION = 1 * 60

local EXPLOSION_TEXTURE = bn_assets.load_texture("spell_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("spell_explosion.animation")
local EXPLODE_SFX = bn_assets.load_audio("explosion_defeatedboss.ogg")

local PRISM_TEXTURE = Resources.load_texture("prism.png")
local PRISM_ANIM_PATH = "prism.animation"
local LAND_SFX = bn_assets.load_audio("golmhit_high.ogg")

local GLIMMER_TEXTURE = Resources.load_texture("glimmer.png")
local GLIMMER_ANIM_PATH = "glimmer.animation"

local bomb = BombLib.new_bomb()
bomb:set_bomb_texture(bn_assets.load_texture("bomb.png"))
bomb:set_bomb_animation_path(bn_assets.fetch_animation_path("bomb.animation"))
bomb:set_bomb_animation_state("DEFAULT")
bomb:set_execute_sfx(bn_assets.load_audio("lob_bomb.ogg"))
bomb:set_peak_elevation(48)
local END_ELEVATION = 48

local function spawn_glimmer_attack(target, hit_props)
  local artifact = Artifact.new()
  artifact:set_texture(GLIMMER_TEXTURE)
  artifact:set_offset(
    math.random(-24, 24),
    math.random(-target:height(), 0)
  )

  local anim = artifact:animation()
  anim:load(GLIMMER_ANIM_PATH)
  anim:set_state("DEFAULT")
  anim:on_complete(function()
    artifact:delete()
  end)

  local spell = Spell.new(Team.Other)
  spell:set_hit_props(hit_props)

  local tile = target:current_tile()
  Field.spawn(spell, tile)

  if TurnGauge.frozen() then
    -- attack when time freeze ends
    spell:set_frozen(true)
    spell.on_update_func = function()
      Field.spawn(artifact, tile)
      spell:attack_tile(tile)
      spell:delete()
    end
  else
    -- attack immediately
    Field.spawn(artifact, tile)
    spell:attack_tile(tile)

    spell.on_update_func = function()
      spell:delete()
    end
  end
end

local WHITE = Color.new(255, 255, 255)
local TRANSPARENT = Color.new(0, 0, 0, 0)

local function create_prism()
  local prism = Obstacle.new(Team.Other)
  prism:set_texture(PRISM_TEXTURE)
  prism:set_height(24)
  prism:set_never_flip(true)
  prism:set_health(150)

  prism:set_hit_props(
    HitProps.new(100, Hit.Flinch, Element.None)
  )

  local prism_anim = prism:animation()
  prism_anim:load(PRISM_ANIM_PATH)
  prism_anim:set_state("LAND")
  prism_anim:on_complete(function()
    prism_anim:set_state("LOOP")
    prism_anim:set_playback(Playback.Loop)
  end)

  prism:add_aux_prop(AuxProp.new():declare_immunity(~Hit.Drag))
  prism:add_aux_prop(
    AuxProp.new()
    :require_hit_flags_absent(Hit.Drain | Hit.Drag | Hit.PierceGuard)
    :decrease_hit_damage("DAMAGE")
  )

  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
  defense_rule.defense_func = function(defense, attacker, defender, hit_props)
    if hit_props.flags & Hit.Drain ~= 0 then
      -- we don't want to reflect GDS LOL
      return
    end

    if hit_props.flags & Hit.PierceGuard ~= 0 then
      prism:delete()
      return
    end

    -- apply drag here since it appears to be ignored with our auxprops
    if hit_props.flags & Hit.Drag ~= 0 then
      local drag = hit_props.drag
      prism:drag(drag.direction, drag.distance)
      -- prism doesn't reflect drag hits
      return
    end

    -- force flicker white since reducing damage to 0 prevents this
    prism:set_color(WHITE)

    -- create hit props for reflecting
    local reflected_hit_props = HitProps.new(
      hit_props.damage,
      Hit.NoCounter,
      Element.None
    )

    local prism_tile = prism:current_tile()
    local prism_x = prism_tile:x()
    local prism_y = prism_tile:y()

    -- remember tiles hit to avoid hitting entities on the same panel more than once
    local tiles_hit = {}

    local attack_search = function(entity)
      if not entity:hittable() then
        return false
      end

      local entity_tile = entity:current_tile()

      if tiles_hit[entity_tile] then
        return
      end

      local x_dist = math.abs(prism_x - entity_tile:x())
      local y_dist = math.abs(prism_y - entity_tile:y())

      if math.max(x_dist, y_dist) == 1 then
        spawn_glimmer_attack(entity, reflected_hit_props)
        tiles_hit[entity_tile] = true
      end

      return false
    end

    Field.find_characters(attack_search)
  end

  prism:add_defense_rule(defense_rule)

  prism.on_spawn_func = function()
    if not prism:current_tile():is_walkable() then
      prism:delete()
      return
    end

    Resources.play_audio(LAND_SFX)
    Field.shake(3, 30)
  end

  local time = 0
  prism.on_update_func = function()
    time = time + 1

    prism:attack_tile()

    if time < LIFETIME - FLICKER_DURATION then
      return
    end

    if time % 2 == 0 then
      prism:set_color(TRANSPARENT)
    end

    if time > LIFETIME then
      prism:delete()
    end
  end

  prism.on_collision_func = function()
    prism:delete()
  end

  prism.on_delete_func = function()
    prism:erase()

    Resources.play_audio(EXPLODE_SFX)

    local explosion = Artifact.new()
    explosion:set_texture(EXPLOSION_TEXTURE)
    explosion:set_elevation(prism:height() // 2)

    local explosion_anim = explosion:animation()
    explosion_anim:load(EXPLOSION_ANIM_PATH)
    explosion_anim:set_state("DEFAULT")
    explosion_anim:on_complete(function()
      explosion:delete()
    end)

    Field.spawn(explosion, prism:current_tile())
  end

  prism.can_move_to_func = function(tile)
    return tile:is_walkable()
  end

  return prism
end

bomb.swap_bomb_func = function(action)
  local prism = create_prism()
  local owner = action:owner()
  prism:set_owner(owner)
  prism:set_facing(owner:facing())

  local spell = Spell.new()
  spell:set_texture(GLIMMER_TEXTURE)

  local spell_anim = spell:animation()
  spell_anim:load(GLIMMER_ANIM_PATH)
  spell_anim:set_state("DEFAULT")
  spell_anim:set_playback(Playback.Loop)

  local time = 0
  spell.on_update_func = function()
    time = time + 1

    if prism:deleted() then
      spell:delete()
      return
    end

    if spell:elevation() == 0 then
      spell:delete()
      Field.spawn(prism, spell:current_tile())
    end
  end

  local component = spell:create_component(Lifetime.Scene)
  component.on_update_func = function()
    local offset = spell:offset()
    local progress = time / 40

    spell:set_offset(
      offset.x,
      -END_ELEVATION * progress
    )
  end

  return spell
end

---@param user Entity
function card_init(user)
  return bomb:create_action(user, function() end)
end
