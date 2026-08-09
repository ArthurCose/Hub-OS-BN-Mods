---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.FallingRock
local FallingRockLib = require("BattleNetwork.FallingRock")

local CHARGE_FORWARD = bn_assets.load_audio("drillarm4.ogg")
local WALL_COLLIDE = bn_assets.load_audio("wall_hit.ogg")

---@param user Entity
function card_dynamic_damage(user)
  return 30 + math.min(5, user:attack_level()) * 10
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
  local action = Action.new(user, "RC_BREAKER_START")
  action:set_lockout(ActionLockout.new_sequence())

  local original_tile
  local invincible = false

  action.on_update_func = function()
    if invincible then
      user:apply_status(Hit.Invincible, 2)
    end
  end

  action.on_execute_func = function()
    local wind_up_step = action:create_step()

    user:set_counterable(true)

    local animation = user:animation()
    animation:on_complete(function()
      invincible = true

      animation:set_state("RC_BREAKER_FIXED_FLARE")
      animation:set_playback(Playback.Loop)

      original_tile = user:current_tile()
      original_tile:reserve_for(user)

      action.can_move_to_func = function(tile)
        return not tile:is_edge() and (tile:is_walkable() or user:ignoring_hole_tiles())
      end

      wind_up_step:complete_step()
    end)

    local move_step = action:create_step()
    Resources.play_audio(CHARGE_FORWARD)
    local attack_step = action:create_step()

    -- attack while moving and skip steps if we land this attack
    local spell = Spell.new(user:team())
    local contact_hit_props = HitProps.from_card(
      props,
      user:context(),
      Drag.new(user:facing(), 1)
    )
    contact_hit_props.flags = contact_hit_props.flags | Hit.Drag
    spell:set_hit_props(contact_hit_props)

    spell.on_collision_func = function(_, other)
      move_step:complete_step()
      attack_step:complete_step()

      local particle = bn_assets.HitParticle.new("BREAK")
      particle:set_offset(
        math.random(-20, 20),
        math.random(-other:height(), 0)
      )
      Field.spawn(particle, spell:current_tile())
    end

    Field.spawn(spell, user:current_tile())

    action:on_end(function()
      spell:delete()
    end)

    -- continue move step implementation
    move_step.on_update_func = function()
      user:set_counterable(false)

      user:current_tile():add_entity(spell)
      spell:attack_tile()

      if user:is_moving() then
        return
      end

      local next_tile = user:get_tile(user:facing(), 1)

      if not next_tile or next_tile:is_edge() then
        Resources.play_audio(WALL_COLLIDE)
        move_step:complete_step()
        return
      end

      if not user:can_move_to(next_tile) then
        move_step:complete_step()
        attack_step:complete_step()
        return
      end

      user:slide(next_tile, 10)
    end

    -- implement attack step
    local rock_hit_props = HitProps.from_card(props, user:context())
    local time = 0
    attack_step.on_update_func = function()
      Field.shake(2, 5)

      if time // 24 > 10 then
        attack_step:complete_step()
        return
      end

      local should_spawn_rock = time % 24 == 0

      time = time + 1

      if not should_spawn_rock then
        return
      end

      local targets = Field.find_characters(function(c)
        return c:hittable() and not c:is_team(user) and not user:is_team(c:current_tile():team())
      end)

      if #targets == 0 then
        return
      end

      local target = targets[math.random(#targets)]

      local team = user:team()
      local warning = Spell.new(team)
      warning:set_tile_highlight(Highlight.Flash)

      local warning_time = 0
      warning.on_update_func = function()
        warning_time = warning_time + 1
        if warning_time < 10 then
          return
        end

        warning:delete()

        local rock = FallingRockLib.create_falling_rock(team, rock_hit_props)
        Field.spawn(rock, warning:current_tile())
      end

      Field.spawn(warning, target:current_tile())
    end

    -- return to our original tile when this is all over
    local return_to_original_tile_step = action:create_step()
    return_to_original_tile_step.on_update_func = function()
      local movement_offset = user:movement_offset()
      user:cancel_movement()
      user:set_movement_offset(0, 0)
      user:set_offset(movement_offset.x, movement_offset.y)

      return_to_original_tile_step.on_update_func = nil
      action.can_move_to_func = nil

      animation:set_state("CHARACTER_MOVE", { { 1, 2 }, { 2, 2 }, { 2, 2 }, { 1, 1 } })

      animation:on_frame(3, function()
        invincible = false

        if original_tile then
          original_tile:add_entity(user)
          original_tile:remove_reservation_for(user)
          original_tile = nil
        end

        user:set_offset(0, 0)
      end)

      animation:on_complete(function()
        animation:set_state("RC_BREAKER_END")
        animation:on_complete(function()
          return_to_original_tile_step:complete_step()
        end)
      end)
    end
  end

  action.on_action_end_func = function()
    user:set_counterable(false)

    if original_tile then
      original_tile:add_entity(user)
      original_tile:remove_reservation_for(user)
    end

    user:set_offset(0, 0)
  end

  return action
end
