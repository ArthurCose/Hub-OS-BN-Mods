---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"

local EXPLOSION_TEXTURE = bn_assets.load_texture("small_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("small_explosion.animation")

local CURSOR_TEXTURE = Resources.load_texture("cursor.png")
local CURSOR_ANIM_PATH = "cursor.animation"

local SHOOT_SFX = bn_assets.load_audio("canguard.ogg")

local SHIELD_IMPACT_TEXTURE = bn_assets.load_texture("shield_impact.png")
local SHIELD_IMPACT_ANIM = bn_assets.fetch_animation_path("shield_impact.animation")
local SHIELD_IMPACT_SFX = bn_assets.load_audio("guard.ogg")

local CANNON_SMOKE_TEXTURE = bn_assets.load_texture("tank_cannon_smoke.png")
local CANNON_SMOKE_ANIM_PATH = bn_assets.fetch_animation_path("tank_cannon_smoke.animation")

---@class _BattleNetwork5.CanGuard.Data
---@field attack number
---@field guards boolean
---@field cursor_slide_time number
---@field attack_cooldown number
---@field attack_loop_endlag number

---@param character Entity
local function has_enemies_ahead(character)
  local current_tile = character:current_tile()
  local is_ahead

  if character:facing() == Direction.Left then
    is_ahead = function(o)
      local tile = o:current_tile()
      return tile:x() < current_tile:x() and tile:y() == current_tile:y()
    end
  else
    is_ahead = function(o)
      local tile = o:current_tile()
      return tile:x() > current_tile:x() and tile:y() == current_tile:y()
    end
  end

  local enemies_ahead = false

  Field.find_characters(function(o)
    if o:hittable() and not o:is_team(character:team()) and is_ahead(o) then
      enemies_ahead = true
    end
    return false
  end)

  return enemies_ahead
end

---@param character Entity
---@param tile Tile
local function tile_has_enemies(character, tile)
  local found_enemies = false

  tile:find_characters(function(entity)
    if
        entity:hittable() and
        Character.from(entity) and
        not character:is_team(entity:team()) and
        character:id() ~= entity:id()
    then
      found_enemies = true
    end

    return false
  end)

  return found_enemies
end

---@param tile Tile
local function spawn_explosion(tile)
  local explosion = Artifact.new()
  explosion:set_texture(EXPLOSION_TEXTURE)
  explosion:set_never_flip()
  explosion:set_layer(-3)
  explosion:set_elevation(16)

  local animation = explosion:animation()
  animation:load(EXPLOSION_ANIM_PATH)
  animation:set_state("DEFAULT")

  animation:on_complete(function()
    explosion:delete()
  end)

  Field.spawn(explosion, tile)
end

---@param character Entity
local function spawn_cannon_smoke(character)
  local smoke = Spell.new()
  smoke:set_facing(character:facing())
  smoke:set_texture(CANNON_SMOKE_TEXTURE)
  smoke:set_layer(-3)
  smoke:set_elevation(16)

  local animation = smoke:animation()
  animation:load(CANNON_SMOKE_ANIM_PATH)
  animation:set_state("DEFAULT")

  animation:on_complete(function()
    smoke:delete()
  end)

  Field.spawn(smoke, character:current_tile())
end

---@param character Entity
---@param data _BattleNetwork5.CanGuard.Data
local function create_attack_action(character, data)
  local action = Action.new(character)
  action:set_lockout(ActionLockout.new_sequence())

  local cursor = Spell.new()
  cursor:set_layer(-4)
  cursor:set_texture(CURSOR_TEXTURE)

  local cursor_anim = cursor:animation()
  cursor_anim:load(CURSOR_ANIM_PATH)
  cursor_anim:set_state("DEFAULT")
  cursor_anim:set_playback(Playback.Loop)

  cursor:set_hit_props(HitProps.new(
    data.attack,
    Hit.Flinch | Hit.Flash,
    Element.None,
    character:context()
  ))
  Field.spawn(cursor, character:current_tile())

  local cursor_slide_step = action:create_step()
  cursor_slide_step.on_update_func = function()
    if cursor:is_moving() then
      return
    end

    if tile_has_enemies(character, cursor:current_tile()) then
      cursor_slide_step:complete_step()
      return
    end

    local next_tile = cursor:get_tile(character:facing(), 1)

    if not next_tile or next_tile:is_edge() then
      cursor_slide_step:complete_step()
      return
    end

    cursor:slide(next_tile, data.cursor_slide_time)
  end

  local initial_delay_step = action:create_step()
  local remaining_initial_delay = 10
  initial_delay_step.on_update_func = function()
    if remaining_initial_delay > 0 then
      remaining_initial_delay = remaining_initial_delay - 1
    else
      initial_delay_step:complete_step()
    end
  end

  local attack_loop_step = action:create_step()
  local attack, cooldown, retarget
  local retarget_allowed = true

  retarget = function()
    if not retarget_allowed then
      attack_loop_step:complete_step()
      return
    end

    local next_tile = character:get_tile(character:facing(), 1)

    while true do
      if not next_tile then
        attack_loop_step:complete_step()
        return
      end

      if tile_has_enemies(character, next_tile) then
        break
      end

      next_tile = next_tile:get_tile(character:facing(), 1)
    end

    next_tile = next_tile --[[@as Tile]]

    -- reposition
    next_tile:add_entity(cursor)

    -- display
    cursor:reveal()
    cursor_anim:set_state("DEFAULT")
    cursor_anim:set_playback(Playback.Loop)

    -- delay before attacking
    local remaining_time = 14
    attack_loop_step.on_update_func = function()
      if remaining_time > 0 then
        remaining_time = remaining_time - 1
        return
      end

      attack_loop_step.on_update_func = nil
      attack()
    end
  end

  cooldown = function()
    local remaining_time = data.attack_cooldown
    attack_loop_step.on_update_func = function()
      if remaining_time > 0 then
        remaining_time = remaining_time - 1
      else
        attack_loop_step.on_update_func = nil
        retarget()
      end
    end
  end

  attack = function()
    local character_anim = character:animation()

    cursor_anim:set_state("LOCK_ON")
    cursor_anim:on_complete(function()
      character:set_counterable(true)

      spawn_cannon_smoke(character)

      character_anim:set_state("ATTACK")
      character_anim:on_frame(2, function()
        Resources.play_audio(SHOOT_SFX)

        cursor:attack_tile()
        cursor:hide()

        spawn_explosion(cursor:current_tile())

        cooldown()
      end)

      character_anim:on_frame(6, function()
        character:set_counterable(false)
      end)
    end)
  end

  attack_loop_step.on_update_func = function()
    attack_loop_step.on_update_func = nil
    attack()
  end

  local attack_loop_endlag_step = action:create_step()
  local endlag_remaining_time = data.attack_loop_endlag
  attack_loop_endlag_step.on_update_func = function()
    if endlag_remaining_time > 0 then
      endlag_remaining_time = endlag_remaining_time - 1
    else
      attack_loop_endlag_step:complete_step()
    end
  end

  action.on_update_func = function()
    if not has_enemies_ahead(character) then
      retarget_allowed = false
    end
  end

  local component = character:create_component(Lifetime.Battle)
  component.on_update_func = function()
    if character:is_inactionable() then
      cursor_anim:pause()
    else
      cursor_anim:resume()
    end
  end

  action.on_action_end_func = function()
    cursor:delete()
    component:eject()
  end

  return action
end

---@param character Entity
---@param data _BattleNetwork5.CanGuard.Data
return function(character, data)
  character:set_texture(TEXTURE)
  character:load_animation(ANIM_PATH)
  character:set_height(40)

  local animation = character:animation()
  animation:set_state("IDLE")

  -- defenses
  character:add_aux_prop(StandardEnemyAux.new())

  local guarding = false

  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
  defense_rule.defense_func = function(defense, attacker, defender, hit_props)
    if not guarding or hit_props.flags & (Hit.Drain | Hit.PierceGuard) ~= 0 then
      return
    end

    defense:block_damage()

    local artifact = Artifact.new()
    artifact:set_texture(SHIELD_IMPACT_TEXTURE)
    artifact:set_offset(
      math.random(-28, 28),
      math.random(-character:height() * 3 // 4, -character:height() // 4)
    )

    local anim = artifact:animation()
    anim:load(SHIELD_IMPACT_ANIM)
    anim:set_state("DEFAULT")
    anim:on_complete(function()
      artifact:erase()
    end)

    Field.spawn(artifact, character:current_tile())

    Resources.play_audio(SHIELD_IMPACT_SFX)
  end

  character:add_defense_rule(defense_rule)

  -- logic
  local attack_delay = 12
  local animating_guard = false
  local animation_complete = true

  character.on_update_func = function()
    if character:has_actions() then
      return
    end

    local enemies_ahead = has_enemies_ahead(character)

    if not animating_guard and enemies_ahead then
      if attack_delay > 0 then
        attack_delay = attack_delay - 1
      else
        character:queue_action(create_attack_action(character, data))
      end

      return
    end

    attack_delay = 12

    -- handle guard
    if not data.guards or not animation_complete then
      return
    end

    if not enemies_ahead and not animating_guard then
      animating_guard = true
      animation_complete = false

      animation:set_state("GUARD")
      animation:on_frame(2, function()
        guarding = true
      end)
      animation:on_complete(function()
        animation_complete = true
      end)
    elseif enemies_ahead and animating_guard then
      animation_complete = false

      animation:set_state("UNGUARD")
      animation:on_complete(function()
        animating_guard = false
        animation_complete = true
      end)
      guarding = false
    end
  end
end
