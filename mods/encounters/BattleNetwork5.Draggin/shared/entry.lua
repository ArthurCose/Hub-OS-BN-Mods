---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.turn_based
local TurnBasedLib = require("dev.konstinople.library.turn_based")

local turn_lock = TurnBasedLib.new_lock()

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"

local FIRE_TEXTURE = bn_assets.load_texture("fire_circle.png")
local FIRE_ANIM_PATH = bn_assets.fetch_animation_path("fire_circle.animation")

local FIRE_SFX = bn_assets.load_audio("dragon1.ogg")

---@class _BattleNetwork5.Draggin.Data
---@field attack number
---@field idle_time number

---@param character Entity
---@param data _BattleNetwork5.Draggin.Data
---@param tile Tile?
local function spawn_fire(character, data, tile)
  if not tile then return end

  local spell = Spell.new(character:team())
  spell:set_facing(character:facing())
  spell:set_hit_props(HitProps.new(
    data.attack,
    Hit.Flinch | Hit.Flash,
    Element.Fire,
    character:context()
  ))

  spell:set_texture(FIRE_TEXTURE)

  local animation = spell:animation()
  animation:load(FIRE_ANIM_PATH)
  animation:set_state("SPAWN")
  animation:on_complete(function()
    animation:set_state("LOOP")
    animation:set_playback(Playback.Loop)
    local completed = 0
    animation:on_complete(function()
      completed = completed + 1
      if completed >= 5 then
        animation:set_state("DESPAWN")
        animation:on_complete(function()
          spell:delete()
        end)
      end
    end)
  end)

  spell.on_update_func = function()
    spell:attack_tile()
  end

  spell.on_collision_func = function()
    local particle = bn_assets.HitParticle.new("FIRE")
    particle:set_offset(
      math.random(-16, 16),
      math.random(-8, 8)
    )
    Field.spawn(particle, spell:current_tile())
  end

  Field.spawn(spell, tile)
end

local direction_tests = {
  Direction.Up,
  Direction.Down,
  Direction.Left,
  Direction.Right,
}

---@param character Entity
---@param data _BattleNetwork5.Draggin.Data
local function create_attack_action(character, data)
  local action = Action.new(character, "ATTACK_START")
  action:set_lockout(ActionLockout.new_sequence())

  local animation = character:animation()

  local counterable_remaining_time = 30
  local counterable_step = action:create_step()
  counterable_step.on_update_func = function()
    if counterable_remaining_time > 0 then
      counterable_remaining_time = counterable_remaining_time - 1
    else
      counterable_step:complete_step()
      character:set_counterable(false)
      animation:set_state("ATTACK_LOOP")
      animation:set_playback(Playback.Loop)
    end
  end

  local attack_remaining_time = 65
  local attack_step = action:create_step()
  attack_step.on_update_func = function()
    if attack_remaining_time > 0 then
      attack_remaining_time = attack_remaining_time - 1
    else
      attack_step:complete_step()
      character:set_counterable(false)
    end
  end

  ---@type [Tile, number][]
  local tiles = {}

  action.on_execute_func = function()
    -- figure out who to target
    local enemies = Field.find_characters(function(e)
      return e:hittable() and not e:is_team(character:team()) and e:id() ~= character:id()
    end)

    if #enemies == 0 then
      action:end_action()
      return
    end

    local target_tile = enemies[math.random(#enemies)]:current_tile()

    -- resolve an initial tile
    local initial_tiles = {}

    for _, direction in ipairs(direction_tests) do
      local tile = target_tile:get_tile(direction, 1)

      if tile and not tile:is_edge() then
        initial_tiles[#initial_tiles + 1] = tile
      end
    end

    if #initial_tiles > 0 then
      local tile = initial_tiles[math.random(#initial_tiles)]
      tiles[#tiles + 1] = { tile, 30 }
    end

    tiles[#tiles + 1] = { target_tile, 42 }

    character:set_counterable(true)
    animation:set_playback(Playback.Loop)
  end

  local time = 0
  action.on_update_func = function()
    if time == 30 then
      Resources.play_audio(FIRE_SFX)
    end

    for _, tuple in ipairs(tiles) do
      local tile = tuple[1]
      local spawn_frame = tuple[2]

      if time < spawn_frame and time >= spawn_frame - 30 then
        tile:set_highlight(Highlight.Flash)
      end

      if time == spawn_frame then
        spawn_fire(character, data, tile)
      end
    end

    time = time + 1
  end

  action.on_action_end_func = function()
    character:set_counterable(false)
    turn_lock:unlock(character)
  end

  return action
end

---@param character Entity
---@param data _BattleNetwork5.Draggin.Data
return function(character, data)
  character:set_texture(TEXTURE)
  character:load_animation(ANIM_PATH)
  character:set_height(53)
  character:set_element(Element.Fire)

  character:ignore_negative_tile_effects()
  character:add_aux_prop(StandardEnemyAux.new())

  local animation = character:animation()

  character.on_idle_func = function(self)
    if not character:deleted() then
      animation:set_state("IDLE")
      animation:set_playback(Playback.Loop)
    end
  end
  character:set_idle()

  local remaining_movements = 3
  local move_delay = data.idle_time

  character.on_update_func = function()
    if character:is_moving() or character:has_actions() then
      return
    end

    if move_delay > 0 then
      move_delay = move_delay - 1
      return
    end

    remaining_movements = remaining_movements - 1
    move_delay = data.idle_time

    if remaining_movements <= 0 then
      remaining_movements = 3

      if turn_lock:request_turn(character) then
        character:queue_action(create_attack_action(character, data))
        return
      end
    end

    character:queue_action(bn_assets.MobMoveAction.new(character, "MEDIUM"))
  end
end
