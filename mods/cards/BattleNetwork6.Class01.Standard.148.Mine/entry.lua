---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = bn_assets.load_texture("mine.png")
local ANIM_PATH = bn_assets.fetch_animation_path("mine.animation")

local APPEAR_SFX = bn_assets.load_audio("mine.ogg")

local EXPLOSION_TEXTURE = bn_assets.load_texture("mine_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("mine_explosion.animation")

local COUNTER = 128

function card_init(user, props)
  local action = Action.new(user)
  action:set_lockout(ActionLockout.new_sequence())

  action.on_execute_func = function()
    local tile_checks = 0
    local step = action:create_step()
    local time = 0

    local mine = Spell.new(Team.Other)
    mine:set_owner(user:team())
    mine:set_frozen(TurnGauge.frozen())

    mine:set_hit_props(HitProps.from_card(props, user:context()))

    mine.on_update_func = function()
      local tile = mine:current_tile()
      local target_list = tile:find_entities(function(ent)
        return
            ent:hittable() and
            (Obstacle.from(ent) or Character.from(ent)) and
            not ent:ignoring_negative_tile_effects()
      end)

      if #target_list > 0 then mine:attack_tile() end
    end

    mine.on_collision_func = function(_, other)
      local explosion = Explosion.new()
      explosion:set_texture(EXPLOSION_TEXTURE)

      local explosion_animation = explosion:animation()
      explosion_animation:load(EXPLOSION_ANIM_PATH)
      explosion_animation:set_state("DEFAULT")

      explosion_animation:on_complete(function()
        explosion:erase()
      end)

      Field.spawn(explosion, other:current_tile())

      mine:erase()
    end

    mine:set_texture(TEXTURE)

    local mine_anim = mine:animation()

    mine_anim:load(ANIM_PATH)
    mine_anim:set_state("DEFAULT")
    mine_anim:set_playback(Playback.Loop)

    local tile_list = Field.find_tiles(function(tile)
      if not tile or tile:is_edge() or not tile:is_walkable() then return false end

      if user:is_team(tile:team()) then
        return false
      end

      local search_fn = function()
        return true
      end

      if #tile:find_obstacles(search_fn) > 0 then
        return false
      end

      if #tile:find_characters(search_fn) > 0 then
        return false
      end

      return true
    end)

    step.on_update_func = function()
      if #tile_list > 0 then
        time = time + 1

        if time == COUNTER then return step:complete_step() end

        local index = math.random(1, #tile_list)
        local destination_tile = tile_list[index]

        tile_checks = tile_checks + 1

        if destination_tile == nil then return end

        if tile_checks == 119 then
          mine:hide()
          step:complete_step()
          return
        end

        if time % 2 == 0 then return end

        if mine:spawned() then
          if destination_tile == mine:current_tile() then
            if index >= math.floor(#tile_list / 2) then index = index - 1 else index = index + 1 end
            destination_tile = tile_list[index]
          end

          destination_tile:add_entity(mine)
        else
          Field.spawn(mine, destination_tile)
        end

        Resources.play_audio(APPEAR_SFX)
      else
        step:complete_step()
      end
    end
  end

  return action
end
