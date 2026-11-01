---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.field_math
local FieldMath = require("dev.konstinople.library.field_math")
---@type dev.konstinople.library.ai
local Ai = require("dev.konstinople.library.ai")
local IteratorLib = Ai.IteratorLib

local TEXTURE = Resources.load_texture("battle.png")
local ANIM_PATH = "battle.animation"

local PLANET_SHADOW_TEXTURE = Resources.load_texture("planet_shadow.png")

local GUARD_SFX = bn_assets.load_audio("guard.ogg")

local EXPLOSION_TEXTURE = bn_assets.load_texture("spell_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("spell_explosion.animation")
local EXPLOSION_SFX = bn_assets.load_audio("explosion_defeatedboss.ogg")

local COSMO_PLANET_SFX = bn_assets.load_audio("bug_power.ogg")
local PLANET_SFX = Resources.load_audio("cosmoman_planet.ogg")
local RINGED_PLANET_SFX = Resources.load_audio("cosmoman_ringed_planet.ogg")
local BIG_PLANET_SFX = Resources.load_audio("cosmoman_planet_big.ogg")

local RING_TOSS_SFX = bn_assets.load_audio("hockey_launch.ogg")
local RING_SFX = Resources.load_audio("cosmoman_ring.ogg")

---@generic T
---@param t table<Rank, T>
---@return table<Rank, T>
local function apply_bn5_ranks(t)
  t[Rank.Alpha] = t[Rank.V2]
  t[Rank.Beta]  = t[Rank.V3]
  t[Rank.Omega] = t[Rank.SP]
  return t
end

---@class _BattleNetwork5.CosmoMan.Props
---@field health number
---@field attack number
---@field idle_time number
---@field planet_health number

---@type table<Rank, _BattleNetwork5.CosmoMan.Props>
local RANK_TO_PROPS = apply_bn5_ranks({
  [Rank.V1] = {
    health = 1000,
    attack = 80,
    idle_time = 45, -- 60
    planet_health = 8,
  },
  [Rank.V2] = {
    health = 1200,
    attack = 100,
    idle_time = 41, -- 56, interpolated
    planet_health = 12,
  },
  [Rank.V3] = {
    health = 1500,
    attack = 200,
    idle_time = 37, -- 52, interpolated
    planet_health = 16,
  },
  [Rank.SP] = {
    health = 1800,
    attack = 220,
    idle_time = 33, -- 48, this is a guess based on 30 FPS videos
    planet_health = 20,
  },
})

--- cosmoman has consistent hit props
---@param entity Entity
---@param props _BattleNetwork5.CosmoMan.Props
local function create_hit_props(entity, props)
  return HitProps.new(
    props.attack,
    Hit.Flinch| Hit.Flash,
    Element.None,
    entity:context()
  )
end

local function facing_multiplier(entity)
  if entity:facing() == Direction.Left then
    return -1
  end
  return 1
end

---@param entity Entity
---@param idle_factory fun(): Action?
---@param select_tile fun(): Tile?
local function create_move_factory(entity, idle_factory, select_tile)
  return function()
    local tile = select_tile()

    if not tile then
      return
    end

    local action = Action.new(entity)
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
      local current_tile = entity:current_tile()

      -- Prevent moving to the same tile
      if tile and current_tile and tile == current_tile then
        tile = nil
      end

      if tile then
        entity:queue_default_player_movement(tile)
      end
    end

    local move_step = action:create_step()
    move_step.on_update_func = function()
      entity:set_facing(entity:current_tile():facing())

      if entity:is_moving() then
        return
      end

      move_step:complete_step()

      -- queue idle if we've successfully completed the movement
      local idle_action = idle_factory()

      if idle_action then
        entity:queue_action(idle_action)
      end
    end

    return action
  end
end

---@param entity Entity
---@param idle_factory fun(): Action?
local function create_random_move_factory(entity, idle_factory)
  return create_move_factory(entity, idle_factory, function()
    return Ai.pick_same_team_tile(entity)
  end)
end

---@param entity Entity
---@param idle_factory fun(): Action?
local function create_far_move_factory(entity, idle_factory)
  return create_move_factory(entity, idle_factory, function()
    local end_tiles = Field.find_tiles(function(tile)
      return
          entity:can_move_to(tile) and
          tile:get_tile(Direction.reverse(tile:facing()), 2) == nil
    end)

    if #end_tiles > 0 then
      return end_tiles[math.random(#end_tiles)]
    end
  end)
end

---@param entity Entity
---@param idle_factory fun(): Action?
local function create_far_center_move_factory(entity, idle_factory)
  return create_move_factory(entity, idle_factory, function()
    local x = 1

    if entity:facing() == Direction.Left then
      x = Field.width() - 2
    end

    local tile = Field.tile_at(x, Field.height() // 2)

    if tile and entity:can_move_to(tile) then
      return tile
    end
  end)
end

---@param team Team
---@param facing Direction
---@param hit_props HitProps
---@param source_tile Tile
local function spawn_meteor(team, facing, hit_props, source_tile)
  local METEOR_WARNING_TIME = 20
  local METEOR_FALL_TIME = 10

  local enemies = Field.find_characters(function(entity)
    return not entity:is_team(team) and entity:hittable()
  end)

  if #enemies == 0 then
    return
  end

  local spawn_tile = enemies[math.random(#enemies)]:current_tile()

  ---@type Tile[]
  local target_tiles = {}

  local function add_tile(tile)
    if tile and not tile:is_edge() then
      target_tiles[#target_tiles + 1] = tile
    end
  end

  add_tile(spawn_tile)
  add_tile(spawn_tile:get_tile(Direction.Up, 1))
  add_tile(spawn_tile:get_tile(Direction.Down, 1))
  add_tile(spawn_tile:get_tile(Direction.Left, 1))
  add_tile(spawn_tile:get_tile(Direction.Right, 1))

  local meteor = Spell.new(team)
  meteor:set_facing(facing)
  meteor:set_hit_props(hit_props)
  meteor:set_texture(TEXTURE)
  meteor:hide()

  local animation = meteor:animation()
  animation:load(ANIM_PATH)
  animation:set_state("METEOR")

  local source_global_x, source_global_y = FieldMath.local_to_global(source_tile, 0, 0)
  local offset_x, offset_y = FieldMath.global_to_relative(spawn_tile, source_global_x, source_global_y)
  offset_y = offset_y - 32

  offset_x, offset_y = offset_x * 0.8, offset_y * 0.8

  local time = 0
  meteor.on_update_func = function()
    time = time + 1

    if time < METEOR_WARNING_TIME then
      for _, tile in ipairs(target_tiles) do
        tile:set_highlight(Highlight.Flash)
      end

      return
    end

    meteor:reveal()

    local progress = (time - METEOR_WARNING_TIME) / METEOR_FALL_TIME

    if progress > 1 then
      meteor:delete()
      meteor:attack_tiles(target_tiles)
      meteor:current_tile():set_state(TileState.Cracked)

      Field.shake(3, 30)
      Resources.play_audio(EXPLOSION_SFX)

      for _, tile in ipairs(target_tiles) do
        local explosion = Artifact.new()
        explosion:set_texture(EXPLOSION_TEXTURE)

        local explosion_anim = explosion:animation()
        explosion_anim:load(EXPLOSION_ANIM_PATH)
        explosion_anim:set_state("DEFAULT")
        explosion_anim:on_complete(function()
          explosion:delete()
        end)

        Field.spawn(explosion, tile)
      end

      return
    end

    local inv_progress = 1 - progress
    meteor:set_offset(offset_x * inv_progress, offset_y * inv_progress)
  end

  Field.spawn(meteor, spawn_tile)
end

---@param entity Entity
---@param props _BattleNetwork5.CosmoMan.Props
---@param amount number
local function spawn_meteors(entity, props, amount)
  if amount == 0 then
    return
  end

  -- prep meteors
  local meteor_spawn_tile = Field.tile_at(entity:current_tile():x(), 0) --[[@as Tile]]

  local team = entity:team()
  local facing = entity:facing()
  local hit_props = create_hit_props(entity, props)

  -- create meteor gate
  local gate = Spell.new()
  gate:set_elevation(40)
  gate:set_texture(TEXTURE)

  local gate_anim = gate:animation()
  gate_anim:load(ANIM_PATH)
  gate_anim:set_state("COSMO_GATE_OPEN")

  gate_anim:on_complete(function()
    gate_anim:set_state("COSMO_GATE_LOOP")
    gate_anim:set_playback(Playback.Loop)
    gate_anim:on_frame(1, function()
      if amount <= 0 then
        gate:delete()
        return
      end

      amount = amount - 1
      spawn_meteor(team, facing, hit_props, meteor_spawn_tile)
    end)
  end)

  local spawn_x = meteor_spawn_tile:x() + facing_multiplier(entity)
  spawn_x = math.min(Field.width() - 1, math.max(0, spawn_x))
  Field.spawn(gate, spawn_x, 0)

  return gate
end

---@param entity Entity
---@param props _BattleNetwork5.CosmoMan.Props
local function create_shield_factory(entity, props)
  local METEOR_CAP = 1

  local prev_gate

  return function()
    if prev_gate and not prev_gate:deleted() then
      -- still spawning meteors
      return
    end

    local action = Action.new(entity, "CHARACTER_GUARD")
    action:set_lockout(ActionLockout.new_sequence())

    local remaining_time = 30

    local step = action:create_step()
    step.on_update_func = function()
      if remaining_time > 0 then
        remaining_time = remaining_time - 1
      else
        step:complete_step()
      end
    end

    local close_gate_step = action:create_step()

    action.on_execute_func = function()
      local animation = entity:animation()
      animation:set_playback(Playback.Loop)

      -- spawn shield
      local shield = Spell.new()
      shield:set_facing(entity:facing())
      shield:set_offset(16 * facing_multiplier(entity), -24)
      shield:set_layer(-1)
      shield:set_texture(TEXTURE)

      local shield_anim = shield:animation()
      shield_anim:load(ANIM_PATH)
      shield_anim:set_state("COSMO_GATE_SHIELD_SPAWN")

      local gate_open = false
      shield.on_spawn_func = function()
        gate_open = true
      end

      Field.spawn(shield, entity:current_tile())

      -- build defense
      local blocked_hits = 0

      local defense_rule = DefenseRule.new(DefensePriority.Action, DefenseOrder.CollisionOnly)

      defense_rule.defense_func = function(defense, attacker, defender, hit_props)
        if not gate_open or hit_props.flags & Hit.Drain ~= 0 then
          return
        end

        defense:block_damage()
        defense:set_responded()

        -- Play guard sound when attack is blocked
        Resources.play_audio(GUARD_SFX)

        local particle = bn_assets.HitParticle.new("GUARD")
        particle:set_offset(
          math.random(-24, 24),
          math.random(-entity:height(), 0)
        )
        Field.spawn(particle, entity:current_tile())

        -- reflect in the shield anim
        shield_anim:set_state("COSMO_GATE_SHIELD")

        -- refresh remaining time
        remaining_time = 30

        -- track blocked hits for retaliation
        blocked_hits = blocked_hits + 1
      end

      entity:add_defense_rule(defense_rule)

      -- handle closing the gate
      local function close_gate()
        entity:remove_defense_rule(defense_rule)

        if not shield:deleted() and shield_anim:state() ~= "COSMO_GATE_SHIELD_CLOSE" then
          shield_anim:set_state("COSMO_GATE_SHIELD_CLOSE")
          shield_anim:on_complete(function()
            shield:delete()
          end)
        end
      end

      close_gate_step.on_update_func = function()
        close_gate_step.on_update_func = nil
        close_gate()
        shield:on_erase(function()
          close_gate_step:complete_step()
          prev_gate = spawn_meteors(entity, props, math.min(blocked_hits, METEOR_CAP))
        end)
      end

      action:on_end(close_gate)
    end

    return action
  end
end

-- modified from ProtoMan.EXE
---@param entity Entity
---@param props _BattleNetwork5.CosmoMan.Props
local function create_reactive_idle_factory(entity, props)
  local reactive_component = entity:create_component(Lifetime.ActiveBattle)
  local ready = false
  local should_block = false

  local block_factory = create_shield_factory(entity, props)

  local installed = {}

  -- Add reactive parry system - automatically shield when player uses cards or charged attacks
  reactive_component.on_update_func = function()
    Field.find_characters(function(e)
      if e:deleted() or installed[e:id()] then
        return false
      end

      installed[e:id()] = true

      if e:id() == entity:id() then
        -- just mark as installed if we're installing on ourselves
        return false
      end

      e:on_delete(function()
        installed[e:id()] = nil
      end)

      local reactive_parry
      reactive_parry = AuxProp.new()
          :require_context_start()
          :require_action(ActionType.Card | ActionType.Charged | ActionType.Normal)
          :intercept_action(function(action)
            -- Check if we're not already performing an action and alive
            if entity:deleted() then
              e:remove_aux_prop(reactive_parry)
            end

            should_block = ready

            return action
          end)

      e:add_aux_prop(reactive_parry)

      return false
    end)
  end

  return function()
    local action = Action.new(entity, "CHARACTER_IDLE")
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
      entity:animation():set_playback(Playback.Loop)
      ready = true
    end

    local step = action:create_step()
    local remaining_time = props.idle_time
    step.on_update_func = function()
      if should_block then
        should_block = false

        local shield_action = block_factory()

        if shield_action then
          entity:queue_action(shield_action)
          step:complete_step()
          return
        end
      end

      if remaining_time > 0 then
        remaining_time = remaining_time - 1
        return
      end

      step:complete_step()
    end

    action.on_action_end_func = function()
      ready = false
      should_block = false
    end

    return action
  end
end

---@param entity Entity
---@param duration number
local function create_idle_factory(entity, duration)
  return function()
    local action = Action.new(entity, "CHARACTER_IDLE")
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
      entity:animation():set_playback(Playback.Loop)
    end

    local step = action:create_step()
    local remaining_time = duration
    step.on_update_func = function()
      if remaining_time > 0 then
        remaining_time = remaining_time - 1
      else
        step:complete_step()
      end
    end

    return action
  end
end

local DIAGONALS = {
  Direction.UpRight,
  Direction.DownRight,
  Direction.DownLeft,
  Direction.UpLeft,
}

---@param entity Entity
---@param props _BattleNetwork5.CosmoMan.Props
local function spawn_ring(entity, props)
  local ring = Spell.new(entity:team())
  ring:set_facing(entity:facing())
  ring:set_hit_props(create_hit_props(entity, props))
  ring:set_texture(TEXTURE)

  local animation = ring:animation()
  animation:load(ANIM_PATH)
  animation:set_state("RING")

  local function rise_for(rise_time, callback)
    local RISE_X = 4
    local RISE_Y = 8

    local x_multi = facing_multiplier(entity)
    local x_offset = 30 * x_multi
    local y_offset = -48
    ring:set_offset(x_offset, y_offset)

    ring.on_update_func = function()
      rise_time = rise_time - 1

      x_offset = x_offset + RISE_X * x_multi
      y_offset = y_offset - RISE_Y
      ring:set_offset(x_offset, y_offset)

      if rise_time <= 0 then
        ring.on_update_func = nil
        callback()
      end
    end
  end

  local function fall_for(fall_time, callback)
    local FALL_Y = 8

    local y_offset = -FALL_Y * fall_time
    ring:set_offset(0, y_offset)

    ring.on_update_func = function()
      fall_time = fall_time - 1

      y_offset = y_offset + FALL_Y
      ring:set_offset(0, y_offset)

      if fall_time <= 0 then
        ring.on_update_func = nil
        callback()
      end
    end
  end

  local function attack_and_idle_for(time, callback)
    ring.on_update_func = function()
      ring:attack_tile()

      time = time - 1

      if time <= 0 then
        ring.on_update_func = nil
        callback()
      end
    end
  end

  ---@param opposing_tile Tile
  local function spin_for(time, opposing_tile, callback)
    local ANGULAR_VEL = math.pi / 8

    local start_x, start_y = FieldMath.local_to_global(ring:current_tile(), 0, 0)
    local opp_x, opp_y = FieldMath.local_to_global(opposing_tile, 0, 0)

    local center_x = (start_x + opp_x) / 2
    local center_y = (start_y + opp_y) / 2

    local center_diff_x = start_x - center_x
    local center_diff_y = start_y - center_y

    local angle = math.atan(center_diff_y, center_diff_x)
    local dist = math.sqrt(center_diff_x * center_diff_x + center_diff_y * center_diff_y)

    ring.on_update_func = function()
      time = time - 1

      local global_x = center_x + math.cos(angle) * dist
      local global_y = center_y + math.sin(angle) * dist

      angle = angle + ANGULAR_VEL

      local tile = FieldMath.global_to_tile_clamped(global_x, global_y)
      tile:add_entity(ring)
      ring:attack_tile()

      local offset_x, offset_y = FieldMath.global_to_relative(tile, global_x, global_y)
      ring:set_offset(offset_x, offset_y * 0.8)

      if time <= 0 then
        ring.on_update_func = nil
        callback()
      end
    end
  end

  rise_for(30, function()
    if entity:deleted() then
      ring:delete()
      return
    end

    -- target a tile to land by

    ---@type Tile[]
    local target_pairs = {}

    ---@param target_tile Tile
    local function add_tile(target_tile)
      for _, direction in ipairs(DIAGONALS) do
        local land_tile = target_tile:get_tile(direction, 1)

        if
            land_tile and
            not land_tile:is_edge() and
            (land_tile:team() ~= entity:team() or land_tile:team() == Team.Other)
        then
          target_pairs[#target_pairs + 1] = { target_tile, land_tile }
        end
      end
    end

    Field.find_characters(function(e)
      if not e:is_team(entity) and e:hittable() then
        add_tile(e:current_tile())
      end

      return false
    end)

    if #target_pairs == 0 then
      -- fall back to a random tile, if we can't find an enemy
      local tiles = Field.find_tiles(function(tile)
        return
            not tile:is_edge() and
            (tile:team() ~= entity:team() or tile:team() == Team.Other)
      end)

      if #tiles > 0 then
        add_tile(tiles[math.random(#tiles)])
      end

      if #target_pairs == 0 then
        -- still no targets? give up
        ring:delete()
        return
      end
    end

    -- resolve the tile to land on

    if #target_pairs == 0 then
      ring:delete()
      return
    end

    local target_tile, land_tile = table.unpack(target_pairs[math.random(#target_pairs)])
    land_tile:add_entity(ring)

    ring:set_tile_highlight(Highlight.Flash)

    fall_for(36, function()
      ring:set_tile_highlight(Highlight.None)

      animation:set_state("RING_WOBBLE")
      animation:set_playback(Playback.Loop)

      attack_and_idle_for(8, function()
        Resources.play_audio(RING_SFX)
        spin_for(32, target_tile, function()
          ring:delete()
        end)
      end)
    end)
  end)

  Field.spawn(ring, entity:current_tile())
end

---@param entity Entity
---@param props _BattleNetwork5.CosmoMan.Props
local function create_ring_factory(entity, props)
  return function()
    local action = Action.new(entity, "TOSS_RING")

    action:on_anim_frame(3, function()
      entity:set_counterable(true)
    end)

    action:on_anim_frame(4, function()
      spawn_ring(entity, props)
      Resources.play_audio(RING_TOSS_SFX)
    end)

    action:on_anim_frame(7, function()
      entity:set_counterable(false)
    end)

    action.on_action_end_func = function()
      entity:set_counterable(false)
    end

    return action
  end
end

---@param entity Entity
---@param props _BattleNetwork5.CosmoMan.Props
---@param state_prefix string
---@param ringed boolean
---@param frames_per_tile number
local function create_planet(entity, props, state_prefix, ringed, frames_per_tile)
  local planet = Obstacle.new(entity:team())
  planet:set_facing(entity:facing())
  planet:set_hit_props(create_hit_props(entity, props))
  planet:set_texture(TEXTURE)
  planet:set_shadow(PLANET_SHADOW_TEXTURE)
  planet:set_height(32)
  planet:set_elevation(16)
  planet:enable_sharing_tile()
  planet:enable_hitbox(false)
  planet:ignore_negative_tile_effects()

  -- make indestructible
  planet:set_health(1000)
  planet:add_aux_prop(AuxProp.new():declare_immunity(~0))

  local defense_rule = DefenseRule.new(DefensePriority.Action, DefenseOrder.CollisionOnly)

  defense_rule.defense_func = function(defense, attacker, defender, hit_props)
    defense:block_damage()

    if hit_props.flags & Hit.Drain ~= 0 then
      return
    end

    Resources.play_audio(GUARD_SFX)

    local particle = bn_assets.HitParticle.new("GUARD")
    particle:set_offset(
      math.random(-24, 24),
      math.random(-planet:height(), 0)
    )
    Field.spawn(particle, planet:current_tile())
  end

  planet:add_defense_rule(defense_rule)

  -- logic tied to animation
  local animation = planet:animation()
  animation:load(ANIM_PATH)
  animation:set_state(state_prefix .. "_SPAWN")
  animation:on_complete(function()
    planet:enable_hitbox(true)

    local state = state_prefix

    if ringed then
      state = state .. "_RINGED"
    end

    animation:set_state(state)
    animation:set_playback(Playback.Loop)

    planet.on_update_func = function()
      planet:attack_tile()

      if planet:is_moving() then
        return
      end

      local next_tile = planet:get_tile(planet:facing(), 1)

      if not next_tile then
        planet:erase()
        return
      end

      planet:slide(next_tile, frames_per_tile)
    end
  end)

  planet.can_move_to_func = function()
    return true
  end

  return planet
end

local WHITE = Color.new(255, 255, 255)

---@param props _BattleNetwork5.CosmoMan.Props
---@param planet Entity
---@param direction Direction
local function spawn_ring_hitbox(props, planet, direction)
  local spawn_tile = planet:get_tile(direction, 1)

  if not spawn_tile then
    return
  end

  local hitbox = Obstacle.new(planet:team())
  hitbox:set_health(props.planet_health)
  hitbox:enable_sharing_tile()
  hitbox:enable_hitbox(false)
  hitbox:ignore_negative_tile_effects()

  hitbox:add_aux_prop(
    AuxProp.new()
    :require_hit_flags_absent(Hit.Drain)
    :with_callback(function()
      if not planet:deleted() then
        planet:set_color(WHITE)
      end
    end)
  )

  hitbox.on_update_func = function()
    if planet:deleted() then
      hitbox:delete()
      return
    end

    hitbox:enable_hitbox(planet:hittable())

    local tile = planet:get_tile(direction, 1)

    if not tile then
      hitbox:delete()
      return
    end

    tile:add_entity(hitbox)
    planet:attack_tile(tile)
  end

  Field.spawn(hitbox, spawn_tile)

  return hitbox
end

---@param entity Entity
---@param props _BattleNetwork5.CosmoMan.Props
local function create_buster_planet(entity, props)
  local planet = create_planet(entity, props, "PLANET", true, 30)

  planet.on_spawn_func = function()
    Resources.play_audio(BIG_PLANET_SFX)

    local hitbox_a = spawn_ring_hitbox(props, planet, Direction.Up)
    local hitbox_b = spawn_ring_hitbox(props, planet, Direction.Down)

    local ring_delete_handler = function()
      if not planet:deleted() then
        local animation = planet:animation()
        animation:set_state("PLANET")
        animation:set_playback(Playback.Loop)
      end

      if hitbox_a then
        hitbox_a:delete()
      end
      if hitbox_b then
        hitbox_b:delete()
      end
    end

    if hitbox_a then
      hitbox_a:on_delete(ring_delete_handler)
    end
    if hitbox_b then
      hitbox_b:on_delete(ring_delete_handler)
    end
  end

  return planet
end

---@param entity Entity
---@param props _BattleNetwork5.CosmoMan.Props
local function create_cosmo_buster_factory(entity, props)
  return function()
    local action = Action.new(entity, "CHARACTER_GUARD")
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
      local animation = entity:animation()
      animation:set_playback(Playback.Loop)

      entity:set_counterable(true)
    end

    local spawn_planets_step = action:create_step()
    local planet_base_y = math.max(2, math.min(Field.height() - 3, entity:current_tile():y()))
    local next_offset_y = math.random(1) * 2 - 1
    local spawned_centered_planet = false
    local remaining_planets = 3
    local time = 0

    local planet_x = 2
    if entity:facing() == Direction.Left then
      planet_x = Field.width() - 3
    end

    spawn_planets_step.on_update_func = function()
      if time == 10 then
        entity:set_counterable(false)
      end

      time = time + 1

      if time % 54 ~= 0 then
        return
      end

      local y_offset = next_offset_y

      if not spawned_centered_planet and math.random(8) == 1 then
        -- random chance to spawn a centered planet
        y_offset = 0
        spawned_centered_planet = true
      else
        -- alternate offset
        next_offset_y = next_offset_y * -1
      end

      local planet = create_buster_planet(entity, props)
      Field.spawn(planet, planet_x, planet_base_y + y_offset)

      -- update remaining planets
      remaining_planets = remaining_planets - 1

      if remaining_planets == 0 then
        spawn_planets_step:complete_step()
      end
    end

    action.on_action_end_func = function()
      entity:set_counterable(false)
    end

    return action
  end
end

---@param entity Entity
---@param props _BattleNetwork5.CosmoMan.Props
local function create_cosmo_planet_factory(entity, props)
  return function()
    local action = Action.new(entity, "COSMO_PLANET_START")
    action:set_lockout(ActionLockout.new_sequence())

    local animation = entity:animation()

    action.on_execute_func = function()
      entity:set_counterable(true)
      Resources.play_audio(COSMO_PLANET_SFX)
    end

    local wind_up_step = action:create_step()
    wind_up_step.on_update_func = function()
      wind_up_step.on_update_func = nil

      animation:on_complete(function()
        local double = Spell.new()
        double:set_facing(entity:facing())
        double:set_texture(TEXTURE)

        local double_anim = double:animation()
        double_anim:load(ANIM_PATH)
        double_anim:set_state("COSMO_PLANET_DOUBLE")
        double_anim:on_complete(function()
          entity:set_counterable(false)
          double_anim:set_state("COSMO_PLANET_LOOP")
          double_anim:set_playback(Playback.Loop)

          wind_up_step:complete_step()
        end)

        double.on_spawn_func = function()
          entity:current_tile():remove_entity(entity)
        end

        Field.spawn(double, entity:current_tile())

        action:on_end(function()
          double:delete()
        end)
      end)
    end

    -- planet spawning logic
    local SPAWN_DIST = 16

    local planet_base_y = math.max(2, math.min(Field.height() - 3, entity:current_tile():y()))

    local planet_x = 2
    if entity:facing() == Direction.Left then
      planet_x = Field.width() - 3
    end

    -- function to avoid spawning planets on the same row
    local y_offsets = { -1, 0, 1 }
    local last_offset, last_non_middle_offset

    local function pick_next_y()
      local offset_y = table.remove(y_offsets, math.random(#y_offsets))

      if last_offset then
        -- allow the last offset to be used again
        y_offsets[#y_offsets + 1] = last_offset
      end

      if last_offset ~= 0 then
        last_non_middle_offset = last_offset
      end

      last_offset = offset_y

      return offset_y
    end

    local next_y = pick_next_y()

    local spawn_planets_step = action:create_step()
    local spawning_time = 0
    local taking_break = false
    local took_break = false
    spawn_planets_step.on_update_func = function()
      spawning_time = spawning_time + 1

      if spawning_time % SPAWN_DIST ~= 0 then
        return
      end

      if taking_break then
        took_break = true
        taking_break = false
        spawning_time = spawning_time - 3
        return
      end

      -- spawn the planet
      local ringed = false
      local slide_duration = 12

      if not took_break and math.random(6) == 1 then
        slide_duration = 11
        ringed = true
        Resources.play_audio(RINGED_PLANET_SFX)
      else
        Resources.play_audio(PLANET_SFX)
      end

      took_break = false

      local planet = create_planet(entity, props, "SMALL_PLANET", ringed, slide_duration)
      Field.spawn(planet, planet_x, planet_base_y + next_y)

      -- see if we've spawned enough planets
      if spawning_time // SPAWN_DIST >= 15 then
        spawn_planets_step:complete_step()
        return
      end

      -- pick a row for the next run
      local prev_in_middle = next_y == 0
      next_y = pick_next_y()

      -- avoid creating a wall
      taking_break =
          prev_in_middle and
          last_non_middle_offset and
          last_non_middle_offset ~= next_y
    end

    action.on_action_end_func = function()
      entity:set_counterable(false)
      entity:current_tile():add_entity(entity)
    end

    return action
  end
end

---@param character Entity
function character_init(character)
  local props = RANK_TO_PROPS[character:rank()] or RANK_TO_PROPS[Rank.V1]

  character:set_name("CosmoMan")
  character:set_height(62)
  character:set_health(props.health)
  character:set_texture(TEXTURE)

  local animation = character:animation()
  animation:load(ANIM_PATH)

  character.on_idle_func = function()
    animation:set_state("CHARACTER_IDLE")
    animation:set_playback(Playback.Loop)
  end
  character:set_idle()

  -- AI

  local ai = Ai.new_ai(character)

  local idle_factory = create_idle_factory(character, props.idle_time)
  -- local random_movement_factory = create_random_move_factory(character, idle_factory)
  local guarded_idle_factory = create_reactive_idle_factory(character, props)
  local guarded_movement_factory = create_random_move_factory(character, guarded_idle_factory)
  local instant_idle_factory = create_idle_factory(character, 0)
  local instant_far_move_factory = create_far_move_factory(character, instant_idle_factory)
  local instant_far_center_move_factory = create_far_center_move_factory(character, instant_idle_factory)
  local ring_factory = create_ring_factory(character, props)
  local cosmo_buster_factory = create_cosmo_buster_factory(character, props)
  local short_idle_factory = create_idle_factory(character, 20)
  local cosmo_planet_factory = create_cosmo_planet_factory(character, props)

  local ring_plan = ai:create_plan()
  ring_plan:set_action_iter_factory(function()
    return IteratorLib.chain(
      IteratorLib.take(2, guarded_movement_factory),
      IteratorLib.take(1, ring_factory)
    )
  end)

  -- spawns planets with rings
  local cosmo_buster_plan = ai:create_plan()
  cosmo_buster_plan:set_usable_after(1)
  cosmo_buster_plan:set_repeat_cooldown(3)
  cosmo_buster_plan:set_action_iter_factory(function()
    return IteratorLib.chain(
      IteratorLib.take(2, guarded_movement_factory),
      IteratorLib.short_circuiting_chain(
        IteratorLib.take(1, instant_far_move_factory),
        IteratorLib.take(1, cosmo_buster_factory),
        IteratorLib.take(1, idle_factory)
      )
    )
  end)

  -- spawns many small planets
  local cosmo_planet_plan = ai:create_plan()
  cosmo_planet_plan:set_usable_after(4)
  cosmo_planet_plan:set_repeat_cooldown(6)
  cosmo_planet_plan:set_action_iter_factory(function()
    return
        IteratorLib.short_circuiting_chain(
          IteratorLib.take(1, function()
            if character:health() < character:max_health() // 2 then
              return guarded_movement_factory()
            end
          end),
          IteratorLib.take(1, guarded_movement_factory),
          IteratorLib.take(1, instant_far_center_move_factory),
          IteratorLib.take(1, short_idle_factory),
          IteratorLib.take(1, cosmo_planet_factory),
          IteratorLib.take(1, idle_factory)
        )
  end)
end
