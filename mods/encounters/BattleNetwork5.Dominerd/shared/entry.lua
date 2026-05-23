---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.turn_based
local TurnBasedLib = require("dev.konstinople.library.turn_based")

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"

local ATTACK_SFX = bn_assets.load_audio("rush_bite.ogg")

local lock = TurnBasedLib.new_per_team_lock()

---@class _BattleNetwork5.Dominerd.Data
---@field attack number
---@field movement_time number
---@field idle_time number
---@field counterable_hold number
---@field bite_endlag number

---Finds the nearest tile containing an enemy ahead
---@param character Entity
local function nearest_enemy_tile_ahead(character)
  local prev_tile = character:current_tile()
  local facing = character:facing()

  while true do
    local tile = prev_tile:get_tile(facing, 1)

    if not tile then
      break
    end

    local enemies_ahead
    tile:find_characters(function(o)
      if o:hittable() and not o:is_team(character:team()) then
        enemies_ahead = true
      end
      return false
    end)

    if enemies_ahead then
      return tile
    end

    prev_tile = tile
  end
end

---@param action Action
---@param dest_callback fun(): Tile
---@param arrived_callback fun()?
local function add_animated_movement_step(action, dest_callback, arrived_callback)
  local character = action:owner()
  local animation = character:animation()

  local dest
  local time = 0
  local movement_step = action:create_step()
  movement_step.on_update_func = function()
    if time == 0 then
      dest = dest_callback()

      local move_particle = bn_assets.MobMove.new("MEDIUM_START")
      move_particle:set_offset(0, -character:height() // 2)
      Field.spawn(move_particle, dest)
    elseif time == 5 then
      animation:set_state("MOVE")

      local move_particle = bn_assets.MobMove.new("MEDIUM_END")
      move_particle:set_offset(0, -character:height() // 2)
      Field.spawn(move_particle, character:current_tile())
    elseif time == 6 then
      dest:add_entity(character)
      movement_step:complete_step()

      if arrived_callback then
        arrived_callback()
      end
    end

    time = time + 1
  end
end

---@param character Entity
---@param data _BattleNetwork5.Dominerd.Data
---@param hidden boolean
---@param defense_aux_prop AuxProp
local function create_attack_action(character, data, hidden, defense_aux_prop)
  local action = Action.new(character, "STOPPED")
  action:set_lockout(ActionLockout.new_sequence())
  action:allow_auto_tile_reservation(false)

  local original_tile = character:current_tile()
  local animation = character:animation()
  local dest = nearest_enemy_tile_ahead(character)

  action.on_execute_func = function()
    animation:set_playback(Playback.Loop)

    if not dest then
      action:end_action()
    end

    if hidden then
      character:sprite():reveal()
    end
  end

  -- attack delay
  local delay_time = 0
  local delay_step = action:create_step()
  delay_step.on_update_func = function()
    if delay_time == data.idle_time then
      delay_step:complete_step()
    end

    delay_time = delay_time + 1
  end

  -- forward movement step
  add_animated_movement_step(action, function()
    dest = nearest_enemy_tile_ahead(character) or dest

    return dest
  end)

  -- attack step
  local bite_spell = Spell.new(character:team())
  bite_spell:set_hit_props(
    HitProps.new(
      data.attack,
      Hit.Flinch | Hit.Flash | Hit.PierceGuard,
      Element.None,
      character:context()
    )
  )

  bite_spell.on_update_func = function()
    bite_spell:attack_tile()
  end

  local attack_step = action:create_step()
  attack_step.on_update_func = function()
    attack_step.on_update_func = nil

    character:remove_aux_prop(defense_aux_prop)

    character:set_counterable(true)

    animation:set_state("COUNTERABLE", { { 1, 2 }, { 2, data.counterable_hold } })
    animation:on_complete(function()
      animation:set_state("ATTACK")

      animation:on_frame(3, function()
        character:set_counterable(false)

        Resources.play_audio(ATTACK_SFX)

        Field.spawn(bite_spell, character:current_tile())
      end)

      animation:on_complete(function()
        attack_step:complete_step()
      end)
    end)
  end

  -- bite endlag
  local bite_endlag_remaining_time = data.bite_endlag
  local bite_endlag_step = action:create_step()
  bite_endlag_step.on_update_func = function()
    bite_endlag_remaining_time = bite_endlag_remaining_time - 1

    if bite_endlag_remaining_time <= 0 then
      bite_endlag_step:complete_step()
      bite_spell:delete()
    end
  end

  -- return steps
  if hidden then
    bite_endlag_remaining_time = bite_endlag_remaining_time + 4
    -- attack delay should always be 16 frames for EX
    delay_time = data.idle_time - 16

    local return_time = 0
    local return_step = action:create_step()
    return_step.on_update_func = function()
      if return_time == 0 then
        animation:set_state("MOVE")

        lock:unlock(character)
      elseif return_time == 1 then
        return_step:complete_step()

        original_tile:add_entity(character)
        character:sprite():hide()

        character:add_aux_prop(defense_aux_prop)
      end

      return_time = return_time + 1
    end
  else
    add_animated_movement_step(
      action,
      function()
        return original_tile
      end,
      function()
        character:add_aux_prop(defense_aux_prop)
      end
    )

    local endlag_time = 0
    local endlag_step = action:create_step()
    endlag_step.on_update_func = function()
      if endlag_time == 0 then
        animation:set_state("IDLE")
        animation:set_playback(Playback.Loop)

        lock:unlock(character)
      elseif endlag_time == 32 then
        endlag_step:complete_step()
      end

      endlag_time = endlag_time + 1
    end
  end

  -- prevent movement from wind and drag
  action.can_move_to_func = function()
    return false
  end

  character:set_layer(-1)
  action.on_action_end_func = function()
    lock:unlock(character)
    bite_spell:delete()

    if character:deleted() then
      return
    end

    character:set_layer(0)
  end

  return action
end

local dominerd_tracker = {}

---@param character Entity
---@param data _BattleNetwork5.Dominerd.Data
return function(character, data)
  character:set_texture(TEXTURE)
  character:load_animation(ANIM_PATH)
  character:set_height(46)

  character:ignore_negative_tile_effects()
  character:add_aux_prop(StandardEnemyAux.new())

  local hit = false
  local defense_aux_prop =
      AuxProp.new()
      :require_hit_flags_absent(Hit.PierceGuard)
      :decrease_total_damage("DAMAGE - 1")
      :with_callback(function()
        hit = true
      end)
  character:add_aux_prop(defense_aux_prop)

  local animation = character:animation()

  character.on_idle_func = function()
    if not character:deleted() then
      animation:set_state("IDLE")
      animation:set_playback(Playback.Loop)
    end
  end
  character:set_idle()

  dominerd_tracker[character:id()] = true
  character:on_delete(function()
    dominerd_tracker[character:id()] = nil
  end)

  local hidden = character:rank() == Rank.EX
  local remaining_idle_time = 0
  ---@type Tile?
  local extra_reservation

  character.on_update_func = function()
    if extra_reservation and character:current_tile() == extra_reservation then
      extra_reservation:remove_reservation_for(character)
      extra_reservation = nil
    end

    if character:is_moving() or character:has_actions() then
      return
    end

    if hidden then
      -- unhide if there's no enemies to defend
      local can_defend = false
      Field.find_characters(function(entity)
        if not dominerd_tracker[entity:id()] and entity:is_team(character:team()) then
          can_defend = true
        end
        return false
      end)

      hidden = can_defend
      character:sprite():set_visible(not hidden)
    end

    -- try attacking
    local should_attack = false

    if hidden then
      should_attack = hit
      hit = false
    else
      should_attack = nearest_enemy_tile_ahead(character) ~= nil
    end

    if should_attack then
      if lock:request_lock(character) then
        character:queue_action(create_attack_action(character, data, hidden, defense_aux_prop))
      end

      return
    end

    if hidden then
      -- teleport movement logic
      if remaining_idle_time > 0 then
        remaining_idle_time = remaining_idle_time - 1
        return
      end

      remaining_idle_time = data.idle_time

      local priority_pool = {}
      local possible_tiles = Field.find_tiles(function(tile)
        if not character:can_move_to(tile) then
          return false
        end

        local tile_behind = tile:get_tile(Direction.reverse(tile:facing()), 1)

        if not tile_behind then
          return true
        end

        local has_ally_behind = false
        tile_behind:find_characters(function(o)
          if not dominerd_tracker[o:id()] and o:is_team(character:team()) and o:hittable() then
            has_ally_behind = true
          end
          return false
        end)

        if has_ally_behind then
          priority_pool[#priority_pool + 1] = tile
        end

        return true
      end)

      if #priority_pool == 0 then
        priority_pool = possible_tiles
      end

      if #priority_pool == 0 then
        return
      end

      local tile = priority_pool[math.random(#priority_pool)]
      tile:add_entity(character)
      character:set_facing(tile:facing())

      return
    end

    -- normal movement logic
    local move_direction = Direction.None

    local current_tile = character:current_tile()
    local character_x, character_y = current_tile:x(), current_tile:y()
    local nearest_enemies = Field.find_nearest_characters(character, function(o)
      if not o:hittable() or o:is_team(character:team()) then
        return false
      end

      local x = o:current_tile():x()

      if character:facing() == Direction.Left then
        return x < character_x
      else
        return x > character_x
      end
    end)

    local nearest_enemy = nearest_enemies[1]
    if not nearest_enemy then
      return
    end

    local enemy_y = nearest_enemy:current_tile():y()

    if enemy_y < character_y then
      move_direction = Direction.Up
    elseif enemy_y > character_y then
      move_direction = Direction.Down
    end

    if move_direction == Direction.None then
      return
    end

    local next_tile = character:get_tile(move_direction, 1)

    if not next_tile or not character:can_move_to(next_tile) then
      return
    end

    character:slide(next_tile, data.movement_time)

    next_tile:reserve_for(character)
    extra_reservation = next_tile
  end
end
