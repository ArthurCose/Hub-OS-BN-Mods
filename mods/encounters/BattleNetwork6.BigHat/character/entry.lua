---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.turn_based
local TurnBasedLib = require("dev.konstinople.library.turn_based")
---@type dev.konstinople.library.ai
local AiLib = require("dev.konstinople.library.ai")
local IteratorLib = AiLib.IteratorLib

local lock = TurnBasedLib.new_per_team_lock()

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"

local BOMB_TEXTURE = bn_assets.load_texture("flashbomb.png")
local BOMB_ANIM_PATH = bn_assets.fetch_animation_path("flashbomb.animation")
local BOMB_SHADOW_TEXTURE = Resources.load_texture("shadow.png")
local LOB_BOMB_SFX = bn_assets.load_audio("lob_bomb.ogg")

local FLASH_SFX = bn_assets.load_audio("flashbomb.ogg")
local FLASH_TEXTURE = bn_assets.load_texture("flashlight.png")
local FLASH_ANIM_PATH = bn_assets.fetch_animation_path("flashlight.animation")

local BOMB_PALETTES = {
  [Rank.V1] = bn_assets.load_texture("flashbomb_1.palette.png"),
  [Rank.V2] = bn_assets.load_texture("flashbomb_2.palette.png"),
  [Rank.V3] = bn_assets.load_texture("flashbomb_3.palette.png"),
  [Rank.SP] = Resources.load_texture("flashbomb_sp.palette.png"),
  [Rank.Rare1] = Resources.load_texture("flashbomb_rare1.palette.png"),
  [Rank.Rare2] = Resources.load_texture("flashbomb_rare2.palette.png"),
}

---@class BattleNetwork6.BigHat._State
---@field has_glasses boolean

---@class BattleNetwork6.BigHat._BombData
---@field damage number
---@field health number
---@field flag Hit
---@field level number

---@type table<Rank, BattleNetwork6.BigHat._BombData>
local BOMB_DATA = {
  [Rank.V1] = {
    damage = 30,
    health = 4,
    flag = Hit.Paralyze,
    level = 1,
  },
  [Rank.V2] = {
    damage = 50,
    health = 8,
    flag = Hit.Blind,
    level = 1,
  },
  [Rank.V3] = {
    damage = 80,
    health = 12,
    flag = Hit.Confuse,
    level = 1,
  },
  [Rank.SP] = {
    damage = 100,
    health = 16,
    flag = Hit.Paralyze,
    level = 2,
  },
  [Rank.Rare1] = {
    damage = 50,
    health = 12,
    flag = Hit.Paralyze,
    level = 2,
  },
  [Rank.Rare2] = {
    damage = 120,
    health = 20,
    flag = Hit.Paralyze,
    level = 3,
  },
}

---@class BattleNetwork6.BigHat._RankData
---@field health number
---@field idle_time number
---@field attack_start_delay number
---@field attack_warn_delay number
---@field endlag number

---@type table<Rank, BattleNetwork6.BigHat._RankData>
local RANK_DATA = {
  [Rank.V1] = {
    health = 100,
    idle_time = 34,
    attack_start_delay = 20,
    attack_warn_delay = 10,
    endlag = 8,
  },
  [Rank.V2] = {
    health = 150,
    idle_time = 26,
    attack_start_delay = 15,
    attack_warn_delay = 10,
    endlag = 12,
  },
  [Rank.V3] = {
    health = 200,
    idle_time = 18,
    attack_start_delay = 10,
    attack_warn_delay = 10,
    endlag = 16,
  },
  [Rank.SP] = {
    health = 250,
    idle_time = 16,
    attack_start_delay = 10,
    attack_warn_delay = 10,
    endlag = 14,
  },
  [Rank.Rare1] = {
    health = 170,
    idle_time = 21,
    attack_start_delay = 12,
    attack_warn_delay = 10,
    endlag = 15,
  },
  [Rank.Rare2] = {
    health = 270,
    idle_time = 16,
    attack_start_delay = 10,
    attack_warn_delay = 10,
    endlag = 18,
  }
}

local PALETTES = {
  [Rank.V1] = Resources.load_texture("v1.palette.png"),
  [Rank.V2] = Resources.load_texture("v2.palette.png"),
  [Rank.V3] = Resources.load_texture("v3.palette.png"),
  [Rank.SP] = Resources.load_texture("sp.palette.png"),
  [Rank.Rare1] = Resources.load_texture("rare1.palette.png"),
  [Rank.Rare2] = Resources.load_texture("rare2.palette.png"),
}

---@param team Team?
---@param hit_props HitProps?
local function spawn_explosion(team, hit_props)
  local explosion = Artifact.new()
  explosion:set_texture(FLASH_TEXTURE)
  explosion:set_layer(-1)
  explosion:sprite():set_scale(20, 20)

  local explosion_anim = explosion:animation()
  explosion_anim:load(FLASH_ANIM_PATH)
  explosion_anim:set_state("DEFAULT")

  explosion_anim:on_complete(function()
    explosion:delete()
  end)

  local color = Resources.white_flash_color()
  explosion.on_update_func = function()
    explosion:sprite():set_color_mode(ColorMode.Multiply)
    explosion:set_color(color)
  end

  local spell = Spell.new(team)
  if hit_props then
    spell:set_hit_props(hit_props)
  end

  spell.on_spawn_func = function()
    Resources.play_audio(FLASH_SFX)

    if hit_props then
      Field.find_tiles(function(tile)
        spell:attack_tile(tile)
        return false
      end)
    end
  end

  Field.spawn(spell, 0, 0)
  Field.spawn(explosion, 0, 0)
end

---@param character Entity
---@param bomb_data BattleNetwork6.BigHat._BombData
---@param state BattleNetwork6.BigHat._State
---@param dest Tile
local function create_bomb(character, bomb_data, state, dest)
  local context = character:context()

  local bomb = Obstacle.new(character:team())
  bomb:set_facing(character:facing())
  bomb:set_health(bomb_data.health)
  bomb:set_hit_props(
    HitProps.new(
      bomb_data.damage,
      Hit.Flinch | Hit.Flash | Hit.PierceGround,
      Element.None,
      context
    )
  )

  bomb:set_texture(BOMB_TEXTURE)
  bomb:set_palette(BOMB_PALETTES[character:rank()] or BOMB_PALETTES[Rank.V1])
  bomb:set_shadow(BOMB_SHADOW_TEXTURE)
  bomb:set_height(19)
  bomb:set_auto_reserve(false)
  bomb:set_layer(-1)

  bomb.can_move_to_func = function()
    return true
  end

  local animation = bomb:animation()
  animation:load(BOMB_ANIM_PATH)
  animation:set_state("AIR")

  -- air logic
  local AIR_TIME = 42
  local start_x, start_y = 16, 28

  if character:facing() == Direction.Left then
    start_x = -start_x
  end

  bomb.on_spawn_func = function()
    bomb:jump(dest, 42, AIR_TIME)
    bomb:set_elevation(start_y)
    bomb:set_offset(start_x, 0)
    bomb:enable_hitbox(false)
  end

  local function despawn_poof()
    bomb:erase()

    local poof = bn_assets.ParticlePoof.new("SMALL")
    Field.spawn(poof, bomb:current_tile())
  end

  local time = 0
  local is_dud = not state.has_glasses
  bomb.on_update_func = function()
    if time < AIR_TIME then
      time = time + 1

      local progress = time / AIR_TIME

      local x = start_x * (1 - progress)
      local y = start_y * (1 - progress)

      bomb:set_elevation(y)
      bomb:set_offset(x, 0)
      return
    end

    bomb:set_elevation(0)
    bomb:set_offset(0, 0)

    -- see if we can land before landing
    local current_tile = bomb:current_tile()

    if not current_tile:is_walkable() then
      despawn_poof()
      return
    end

    local has_ally = false
    current_tile:find_characters(function(entity)
      if entity:is_team(bomb:team()) then
        has_ally = true
      end
      return false
    end)

    if has_ally then
      despawn_poof()
      return
    end

    -- ground logic
    animation:set_state("FLASH")
    animation:set_playback(Playback.Loop)
    bomb:enable_hitbox()

    -- reserve our tile only if it isn't already reserved
    local reserved_tile = false

    if not current_tile:is_reserved() then
      current_tile:reserve_for(bomb)
      bomb:set_auto_reserve(true)
      reserved_tile = true
    end

    -- avoid further movement now that we've landed
    bomb.can_move_to_func = function()
      return false
    end

    time = 0
    bomb.on_update_func = function()
      bomb:attack_tile()

      -- make sure our tile is reserved
      if not reserved_tile and not current_tile:is_reserved() then
        current_tile:reserve_for(bomb)
        bomb:set_auto_reserve(true)
        reserved_tile = true
      end

      time = time + 1

      if time < 60 then
        return
      end

      bomb:erase()

      if is_dud then
        spawn_explosion()
        return
      end

      local hit_props = HitProps.new(
        0,
        bomb_data.flag | Hit.PierceInvis | Hit.Flinch,
        Element.None,
        context
      )
      hit_props.status_durations[bomb_data.flag] = Hit.duration_for(bomb_data.flag, bomb_data.level)
      spawn_explosion(bomb:team(), hit_props)
    end
  end

  bomb.on_collision_func = function()
    bomb:erase()

    local hit_particle = bn_assets.HitParticle.new("PEASHOT")
    hit_particle:set_offset(math.random(-20, 20), math.random(-12, 12))

    Field.spawn(hit_particle, bomb:current_tile())
  end

  return bomb
end

---@param character Entity
local function spawn_blown_glasses(character)
  local artifact = Artifact.new()
  artifact:set_facing(character:facing())
  artifact:set_texture(TEXTURE)
  artifact:set_palette(character:palette())
  artifact:set_layer(-1)

  local animation = artifact:animation()
  animation:load(ANIM_PATH)
  animation:set_state("SPINNING_GLASSES")
  animation:set_playback(Playback.Loop)

  local x_multiplier = -1

  if character:facing() == Direction.Left then
    x_multiplier = 1
  end

  local x_offset = 0
  local elevation = 26

  artifact.on_update_func = function()
    x_offset = x_offset + 6
    elevation = elevation + 4

    artifact:set_offset(x_offset * x_multiplier, -elevation)

    if x_offset > Field.width() * Tile:width() then
      artifact:erase()
    end
  end

  artifact.on_spawn_func = function()
    artifact:set_offset(x_offset * x_multiplier, -elevation)
  end

  Field.spawn(artifact, character:current_tile())
end

---@param action Action
---@param state BattleNetwork6.BigHat._State
local function handle_wind(action, state)
  if not state.has_glasses then
    return function() end
  end

  local character = action:owner()
  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

  local cleanup = function()
    character:remove_defense_rule(defense_rule)
  end

  defense_rule.defense_func = function(defense, _, _, hit_props)
    if not state.has_glasses or defense:damage_blocked() then
      return
    end

    if hit_props.element == Element.Wind or hit_props.secondary_element == Element.Wind then
      state.has_glasses = false
      character:set_idle()
      action:end_action()
      cleanup()

      spawn_blown_glasses(character)
    end
  end

  character:add_defense_rule(defense_rule)

  action:on_end(cleanup)

  return cleanup
end

---@param character Entity
---@param state BattleNetwork6.BigHat._State
local function resolve_bomb_dest_tile(character, state)
  if state.has_glasses then
    local tile = character:get_tile(character:facing(), 3)

    if not tile then
      return
    end

    -- avoid throwing backrowed bombs
    local next_tile = tile:get_tile(character:facing(), 1)

    if not next_tile or next_tile:is_edge() then
      return
    end

    return tile
  end

  local tiles = Field.find_tiles(function(tile)
    return
        (tile:team() == character:team() or tile:team() == Team.Other) and
        not tile:is_edge() and
        not tile:is_reserved()
  end)

  if #tiles > 0 then
    return tiles[math.random(#tiles)]
  end
end

---@param character Entity
---@param bomb_data BattleNetwork6.BigHat._BombData
---@param rank_data BattleNetwork6.BigHat._RankData
---@param state BattleNetwork6.BigHat._State
local function create_attack_factory(character, bomb_data, rank_data, state)
  return function()
    if not lock:request_turn(character) then
      return
    end

    local action = Action.new(character)
    action:set_lockout(ActionLockout.new_sequence())

    local cleanup_wind_handler = handle_wind(action, state)

    ---@type Tile
    local dest_tile

    local warn_step = action:create_step()
    local warn_time = 0
    warn_step.on_update_func = function()
      if warn_time == 0 then
        dest_tile = resolve_bomb_dest_tile(character, state) --[[@as Tile]]

        if not dest_tile then
          action:end_action()
          return
        end
      end

      if warn_time >= rank_data.attack_warn_delay then
        cleanup_wind_handler()
        warn_step:complete_step()
      end

      dest_tile:set_highlight(Highlight.Flash)

      warn_time = warn_time + 1
    end

    local throw_step = action:create_step()
    throw_step.on_update_func = function()
      throw_step.on_update_func = nil

      Resources.play_audio(LOB_BOMB_SFX)

      local animation = character:animation()
      if state.has_glasses then
        animation:set_state("THROW")
      else
        animation:set_state("BLIND_THROW")
      end
      animation:set_playback(Playback.Loop)

      animation:on_frame(4, function()
        local bomb = create_bomb(character, bomb_data, state, dest_tile)
        Field.spawn(bomb, character:current_tile())
      end)

      animation:on_complete(function()
        throw_step:complete_step()
        character:set_idle()

        -- start handling wind again
        handle_wind(action, state)
      end)
    end

    local endlag_step = action:create_step()
    local endlag_time = 0
    endlag_step.on_update_func = function()
      if endlag_time < rank_data.endlag then
        endlag_time = endlag_time + 1
      else
        endlag_step:complete_step()
      end
    end

    action.on_action_end_func = function()
      lock:end_turn(character)
    end

    return action
  end
end

---@param character Entity
---@param data BattleNetwork6.BigHat._RankData
---@param state BattleNetwork6.BigHat._State
---@param dest_callback fun(): Tile?
local function create_movement_factory(character, data, state, dest_callback)
  local animation = character:animation()

  return function()
    local action = Action.new(character)
    action:set_lockout(ActionLockout.new_sequence())

    handle_wind(action, state)

    local idle_step = action:create_step()
    local remaining_idle_time = data.idle_time
    idle_step.on_update_func = function()
      if character:is_moving() then
        return
      end

      if remaining_idle_time > 0 then
        remaining_idle_time = remaining_idle_time - 1
      else
        idle_step:complete_step()
      end
    end

    ---@type Tile?
    local next_tile
    local movement_step = action:create_step()
    local movement_time = 0
    movement_step.on_update_func = function()
      if movement_time == 0 then
        next_tile = dest_callback()

        if next_tile then
          local poof = bn_assets.MobMove.new("MEDIUM_START")
          poof:set_elevation(character:height() // 2)
          Field.spawn(poof, next_tile)
          next_tile:reserve_for(character)
        end
      elseif movement_time == 2 and next_tile then
        local poof = bn_assets.MobMove.new("MEDIUM_END")
        poof:set_elevation(character:height() // 2)
        Field.spawn(poof, character:current_tile())
      elseif movement_time == 3 and next_tile then
        next_tile:remove_reservation_for(character)
        next_tile:add_entity(character)
        character:set_facing(next_tile:facing())

        if state.has_glasses then
          animation:set_state("MOVED")
        end
      elseif movement_time >= 7 then
        movement_step:complete_step()
      end

      movement_time = movement_time + 1
    end

    action.on_action_end_func = function()
      if character:deleted() then
        return
      end

      if next_tile then
        next_tile:add_entity(character)
        character:set_facing(next_tile:facing())
      end
    end

    return action
  end
end

---@param character Entity
function character_init(character)
  local rank = character:rank()
  local bomb_data = BOMB_DATA[rank]
  local data = RANK_DATA[rank]

  ---@type BattleNetwork6.BigHat._State
  local state = { has_glasses = true }

  character:set_texture(TEXTURE)
  character:load_animation(ANIM_PATH)
  character:set_palette(PALETTES[rank] or PALETTES[Rank.V1])
  character:set_health(data.health)
  character:set_height(39)

  local animation = character:animation()
  animation:set_state("IDLE")

  character.on_idle_func = function()
    if character:deleted() then
      return
    end

    if state.has_glasses then
      animation:set_state("IDLE")
    else
      animation:set_state("FLAIL")
      animation:set_playback(Playback.Loop)
    end
  end

  character:add_aux_prop(StandardEnemyAux.new())

  -- AI

  local ai = AiLib.new_ai(character)

  local movement_factory = create_movement_factory(character, data, state, function()
    local tiles = Field.find_tiles(function(tile)
      return character:can_move_to(tile) and tile ~= character:current_tile()
    end)

    if #tiles == 0 then
      return nil
    end

    return tiles[math.random(#tiles)]
  end)

  local setup_movement_factory = create_movement_factory(character, data, state, function()
    local nearest_enemies = Field.find_characters(function(entity)
      return not entity:is_team(character:team()) and entity:id() ~= character:id()
    end)
    local nearest_y = nearest_enemies[1] and nearest_enemies[1]:current_tile():y()

    local tiles = Field.find_tiles(function(tile)
      -- avoid the same row as the player
      if nearest_y and nearest_y == tile:y() then
        return false
      end

      -- see if we could move to this tile
      if not character:can_move_to(tile) or tile == character:current_tile() then
        return false
      end

      -- make sure the bomb can land
      local bomb_dest_tile = tile:get_tile(tile:facing(), 3)

      if not bomb_dest_tile or not bomb_dest_tile:is_walkable() or bomb_dest_tile:is_reserved() then
        return false
      end

      -- make sure we're not going to backrow
      local edge_check_tile = bomb_dest_tile:get_tile(tile:facing(), 1)

      if not edge_check_tile or edge_check_tile:is_edge() then
        return false
      end

      return true
    end)

    if #tiles == 0 then
      return nil
    end

    return tiles[math.random(#tiles)]
  end)

  local attack_factory = create_attack_factory(character, bomb_data, data, state)

  local plan = ai:create_plan()
  plan:set_action_iter_factory(function()
    return IteratorLib.chain(
      IteratorLib.take(3, movement_factory),
      IteratorLib.take(1, setup_movement_factory),
      IteratorLib.take(1, attack_factory)
    )
  end)
end
