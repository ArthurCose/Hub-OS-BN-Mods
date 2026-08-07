---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local PULL_SFX = bn_assets.load_audio("wind_burst.ogg")
local BREAK_SFX = Resources.load_audio("dust_breaker.ogg")

---@param user Entity
function card_dynamic_damage(user)
  return 90 + math.min(5, user:attack_level()) * 20
end

local function spawn_pull_spell(user, tile)
  local spell = Hitbox.new(user:team())
  spell:set_hit_props(HitProps.new(0, Hit.Drain, Element.Wind))

  local pull_direction = user:facing_away()
  spell.on_attack_func = function(_, other)
    if not Character.from(other) then
      return
    end

    local next_tile = spell:get_tile(pull_direction, 1)

    if next_tile then
      other:slide(next_tile, 4)
    end
  end

  Field.spawn(spell, tile)
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
  local action = Action.new(user)
  action:set_lockout(ActionLockout.new_sequence())

  local animation = user:animation()

  action.on_execute_func = function()
    animation:set_state("DUST_BREAKER_PULL")
    animation:set_playback(Playback.Loop)
    Resources.play_audio(PULL_SFX)

    animation:on_frame(1, function()
      local i = 1

      while true do
        local tile = user:get_tile(user:facing(), i)

        if tile == nil then
          break
        end

        spawn_pull_spell(user, tile)
        i = i + 1
      end
    end)
  end

  local remaining_time = 32
  local pull_step = action:create_step()
  pull_step.on_update_func = function()
    remaining_time = remaining_time - 1

    if remaining_time <= 0 then
      pull_step:complete_step()
    end
  end

  local attack_step = action:create_step()
  attack_step.on_update_func = function()
    attack_step.on_update_func = nil

    user:set_counterable(true)

    animation:set_state("DUST_BREAKER")

    animation:on_frame(2, function()
      user:set_counterable(false)
    end)

    animation:on_frame(4, function()
      local tile = user:get_tile(user:facing(), 1)

      if not tile then
        return
      end

      local hit_props = HitProps.from_card(props, user:context())
      local spell = Hitbox.new(user:team())
      spell:set_hit_props(hit_props)
      Field.spawn(spell, tile)
      Resources.play_audio(BREAK_SFX)
    end)

    animation:on_complete(function()
      attack_step:complete_step()
    end)
  end

  action.on_action_end_func = function()
    user:set_counterable(false)
  end

  return action
end
