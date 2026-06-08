---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.ai
local AiLib = require("dev.konstinople.library.ai")
local IteratorLib = AiLib.IteratorLib
---@type dev.konstinople.library.turn_based
local TurnBasedLib = require("dev.konstinople.library.turn_based")

local turn_lock = TurnBasedLib.new_per_team_lock()

local TEXTURE = "battle.grayscale.png"
local ANIM_PATH = "battle.animation"

local EXPLOSION_TEXTURE = bn_assets.load_texture("tank_cannon_blast.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("tank_cannon_blast.animation")

local IMPACT_TEXTURE = bn_assets.load_texture("tank_cannon_hit_effect.png")
local IMPACT_ANIM_PATH = bn_assets.fetch_animation_path("tank_cannon_hit_effect.animation")

local MOVE_SFX = bn_assets.load_audio("tankcannon_mob_move.ogg")
local WINDUP_SFX = bn_assets.load_audio("tankcannon_mob_windup.ogg")
local SHOOT_SFX = bn_assets.load_audio("tankcannon_fire.ogg")
local IMPACT_SFX = bn_assets.load_audio("tankcannon_main.ogg")

local function create_boom(catack, damage)
  local hit_props = HitProps.new(
    damage,
    Hit.Drag | Hit.Flinch | Hit.Flash,
    Element.None,
    catack:context(),
    Drag.new(catack:facing(), 1)
  )

  local spell = Spell.new(catack:team())
  spell:set_facing(catack:facing())
  spell:set_hit_props(hit_props)

  spell.on_update_func = function()
    spell:attack_tile()

    if spell:is_moving() then
      return
    end

    if spell:current_tile():is_edge() then
      spell:delete()

      -- rewind to attack the wall
      local prev_tile = spell:get_tile(spell:facing_away(), 1)

      if not prev_tile then
        return
      end

      prev_tile:add_entity(spell)

      -- spawn artifact
      local artifact = Artifact.new()
      artifact:set_facing(spell:facing())
      artifact:set_texture(EXPLOSION_TEXTURE)
      artifact:sprite():set_layer(-2)

      local anim = artifact:animation()
      anim:load(EXPLOSION_ANIM_PATH)
      anim:set_state("DEFAULT")
      anim:on_complete(function()
        artifact:delete()
      end)

      Field.spawn(artifact, spell:current_tile())

      -- attack tiles
      hit_props.damage = hit_props.damage // 2
      hit_props.flags = hit_props.flags & ~Hit.Drag
      hit_props.flags = hit_props.flags | Hit.PierceGround
      spell:set_hit_props(hit_props)

      spell:attack_tile()
      spell:attack_tile(spell:get_tile(Direction.Up, 1))
      spell:attack_tile(spell:get_tile(Direction.Down, 1))

      -- more effects
      Resources.play_audio(IMPACT_SFX)
      Field.shake(10, 30)
    end

    local dest = spell:get_tile(spell:facing(), 1)
    spell:slide(dest, 1)
  end

  spell.on_collision_func = function()
    spell:delete()
  end

  spell.on_attack_func = function()
    spell.on_attack_func = nil

    Resources.play_audio(IMPACT_SFX)

    local artifact = Artifact.new()
    artifact:set_facing(spell:facing())
    artifact:set_texture(IMPACT_TEXTURE)
    artifact:sprite():set_layer(-2)
    artifact:set_elevation(16)

    local anim = artifact:animation()
    anim:load(IMPACT_ANIM_PATH)
    anim:set_state("DEFAULT")
    anim:on_complete(function()
      artifact:delete()
    end)

    Field.spawn(artifact, spell:current_tile())
  end

  Resources.play_audio(SHOOT_SFX)

  return spell
end

---@param catack Entity
---@param move_time number
---@param damage number
local function create_movement_factory(catack, move_time, damage)
  return function()
    local action = Action.new(catack, "FORWARD")
    action:set_lockout(ActionLockout.new_sequence())

    local needs_rewind = true
    ---@type Tile?
    local reserved_tile
    local dir_multiplier = 1
    local direction

    action.on_execute_func = function()
      local anim = catack:animation()
      anim:set_playback(Playback.Loop)

      direction = catack:facing()
      local dest = catack:get_tile(direction, 1)

      -- move backwards if a hole or ally is preventing us from moving forward
      if not dest or ((dest:team() == catack:team() and dest:is_reserved()) or not dest:is_walkable()) then
        direction = Direction.reverse(direction)
        dest = catack:get_tile(direction, 1)
        dir_multiplier = dir_multiplier * -1

        if not dest or ((dest:team() == catack:team() and dest:is_reserved()) or not dest:is_walkable()) then
          -- if we still can't move then end the action
          action:end_action()
          return
        end
      end

      if
      -- special liberation checks
          not (dest:team() == catack:team() and dest:facing() ~= catack:facing()) and
          not (dest:team() ~= catack:team() and dest:facing() == catack:facing())
      then
        dest:set_team(catack:team(), catack:facing())

        -- make sure we've successfully changed the tile's team
        if dest:team() == catack:team() then
          needs_rewind = false
          reserved_tile = dest
          dest:reserve_for(catack)
        end
      end

      if catack:facing() == Direction.Left then
        dir_multiplier = dir_multiplier * -1
      end

      Resources.play_audio(MOVE_SFX)
    end

    local step = action:create_step()
    local movement_time = 0
    step.on_update_func = function()
      movement_time = movement_time + 1

      local progress = movement_time / move_time

      if progress >= 1 then
        step:complete_step()
        return
      end

      if movement_time == move_time // 2 then
        local dest = catack:get_tile(direction, 1)

        if dest then
          if needs_rewind then
            local hitbox = Hitbox.new(catack:team())
            hitbox:set_hit_props(
              HitProps.new(
                damage,
                Hit.Flinch | Hit.Flash,
                Element.None,
                catack:context()
              )
            )
            Field.spawn(hitbox, dest)
          else
            dest:add_entity(catack)
          end
        end
      end

      if movement_time >= move_time // 2 then
        if needs_rewind then
          progress = 1 - progress
        else
          progress = progress - 1
        end
      end

      catack:set_offset(progress * dir_multiplier * Tile:width(), 0)
    end

    action.can_move_to_func = function()
      return false
    end

    action.on_action_end_func = function()
      if reserved_tile then
        reserved_tile:remove_reservation_for(catack)
      end

      if not catack:deleted() then
        catack:set_offset(0, 0)
      end
    end

    return action
  end
end

---@param catack Entity
---@param damage number
local function create_attack_factory(catack, damage)
  return function()
    if not turn_lock:request_lock(catack) then
      return
    end

    local action = Action.new(catack, "APPEAR")
    action:set_lockout(ActionLockout.new_sequence())

    local step = action:create_step()

    action.on_execute_func = function()
      Resources.play_audio(WINDUP_SFX)
      catack:set_counterable(true)

      local anim = catack:animation()
      anim:on_complete(function()
        anim:set_state("SHOOT")
        anim:on_frame(3, function()
          catack:set_counterable(false)

          local tile_ahead = catack:get_tile(catack:facing(), 1)

          if tile_ahead then
            local boom = create_boom(catack, damage)
            Field.spawn(boom, tile_ahead)
          end

          anim:set_state("HIDE")
          anim:on_complete(function()
            step:complete_step()
          end)
        end)
      end)
    end

    action.on_action_end_func = function()
      turn_lock:unlock(catack)
    end

    return action
  end
end

---@param catack Entity
---@param duration number
local function create_idle_factory(catack, duration)
  return function()
    local action = Action.new(catack, "IDLE")
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
      local anim = catack:animation()
      anim:set_playback(Playback.Loop)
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

---@param catack Entity
function character_init(catack)
  -- private variables
  local idle_time = 0
  local move_time = 0
  local attack = 0

  -- visuals
  catack:set_name("Catack")
  catack:set_height(36)
  catack:set_texture(TEXTURE)
  catack:load_animation(ANIM_PATH)
  catack:animation():set_state("IDLE")

  local rank = catack:rank()

  if rank == Rank.V1 then
    catack:set_health(130)
    idle_time = 120
    move_time = 200
    attack = 70
    catack:set_palette(Resources.load_texture("v1.palette.png"))
  elseif rank == Rank.V2 then
    catack:set_health(160)
    catack:set_name("Cateen")
    catack:hide_rank()
    idle_time = 120
    move_time = 60
    attack = 100
    catack:set_palette(Resources.load_texture("v2.palette.png"))
  elseif rank == Rank.V3 then
    catack:set_health(220)
    catack:set_name("Catpult")
    catack:hide_rank()
    idle_time = 90
    move_time = 60
    attack = 150
    catack:set_palette(Resources.load_texture("v3.palette.png"))
  elseif rank == Rank.SP then
    catack:set_health(260)
    idle_time = 60
    move_time = 30
    attack = 200
    catack:set_palette(Resources.load_texture("sp.palette.png"))
  elseif rank == Rank.Rare1 then
    catack:set_health(200)
    idle_time = 60
    move_time = 30
    attack = 130
    catack:set_palette(Resources.load_texture("rare1.palette.png"))
  elseif rank == Rank.Rare2 then
    catack:set_health(280)
    idle_time = 100
    move_time = 30
    attack = 200
    catack:set_palette(Resources.load_texture("rare2.palette.png"))
  end

  catack:add_aux_prop(StandardEnemyAux.new())

  local move_factory = create_movement_factory(catack, move_time, attack)
  local attack_factory = create_attack_factory(catack, attack)
  local idle_factory = create_idle_factory(catack, idle_time)

  local ai = AiLib.new_ai(catack)
  local plan = ai:create_plan()
  plan:set_action_iter_factory(function()
    return IteratorLib.chain(
      IteratorLib.take(1, idle_factory),
      IteratorLib.take(1, move_factory),
      IteratorLib.take(1, attack_factory)
    )
  end)
end
