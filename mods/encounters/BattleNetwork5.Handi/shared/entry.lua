---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type _BattleNetwork5.Handi.TimebombLib
local TimeBombLib = require("./timebombs.lua")

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"

---@class _BattleNetwork5.Handi.Data
---@field attack number
---@field idle_time number
---@field bomb_health number
---@field spawns_dud boolean

-- start delay = 40, unless there's a second for all versions (then it's 10)?

---@param character Entity
---@param props _BattleNetwork5.Handi.Data
local function queue_plant_bomb_action(character, props)
  local action = Action.new(character)
  action:set_lockout(ActionLockout.new_sequence())

  local animation = character:animation()

  local step = action:create_step()

  action.on_execute_func = function()
    animation:set_state("HIDE")
    animation:on_complete(function()
      character:set_counterable(true)

      -- teleport to a random tile
      local tiles = Field.find_tiles(function(tile)
        if not character:can_move_to(tile) then
          return false
        end

        local tile_ahead = tile:get_tile(tile:facing(), 1)
        return tile_ahead ~= nil and not character:is_team(tile_ahead:team())
      end)

      if #tiles > 0 then
        local tile = tiles[math.random(#tiles)]
        tile:add_entity(character)
        character:set_facing(tile:facing())
      end

      -- reappear
      animation:set_state("APPEAR")
      animation:on_frame(12, function()
        character:set_counterable(false)
      end)

      -- spawn timebomb
      animation:on_frame(14, function()
        local tile_ahead = character:get_tile(character:facing(), 1)

        if not tile_ahead then
          step:complete_step()
          return
        end

        if not tile_ahead:is_walkable() or character:is_team(tile_ahead:team()) then
          step:complete_step()

          local poof = bn_assets.MobMove.new("MEDIUM_END")
          poof:set_elevation(8)
          Field.spawn(poof, tile_ahead)
          return
        end

        local hit_props = HitProps.new(
          props.attack,
          Hit.Flinch | Hit.Flash,
          Element.None,
          character:context()
        )

        local builder = TimeBombLib.new_builder()
        builder:set_health(props.bomb_health)

        local bomb

        if props.spawns_dud and math.random(3) == 1 then
          bomb = builder:spawn_dud(hit_props, tile_ahead)
        else
          bomb = builder:spawn(hit_props, tile_ahead)
        end


        -- disable friendly fire
        bomb:set_team(character:team())

        bomb:on_erase(function()
          step:complete_step()
        end)
      end)

      animation:on_complete(function()
        animation:set_state("ATTACK_IDLE")
        animation:set_playback(Playback.Loop)
      end)
    end)
  end

  action.on_action_end_func = function()
    character:set_counterable(false)
  end


  character:queue_action(action)
end

local HANDI_SPAWNED = {}

---@param character Entity
---@param props _BattleNetwork5.Handi.Data
return function(character, props)
  character:set_texture(TEXTURE)
  character:set_height(50)

  character:add_aux_prop(StandardEnemyAux.new())

  local animation = character:animation()
  animation:load(ANIM_PATH)
  animation:set_state("IDLE")

  local attack_delay = 40

  character.on_spawn_func = function()
    if HANDI_SPAWNED[character:team()] then
      attack_delay = 10
    else
      HANDI_SPAWNED[character:team()] = true
    end
  end

  character.on_idle_func = function()
    animation:set_state("IDLE")
  end

  character.on_update_func = function()
    if character:has_actions() then
      return
    end

    if attack_delay > 0 then
      attack_delay = attack_delay - 1
      return
    end

    attack_delay = props.idle_time
    queue_plant_bomb_action(character, props)
  end
end
