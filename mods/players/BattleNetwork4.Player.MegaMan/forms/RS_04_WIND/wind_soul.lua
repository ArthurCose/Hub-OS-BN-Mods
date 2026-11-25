local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.WindGust
local WindGustLib = require("BattleNetwork.WindGust")

local backward_gust_builder = WindGustLib.new_wind_gust()
backward_gust_builder:set_despawn_on_team_tile()

local GUST_TEXTURE = bn_assets.load_texture("wind_puff.png")
local GUST_ANIM_PATH = bn_assets.fetch_animation_path("wind_puff.animation")
local GUST_SFX = bn_assets.load_audio("wind_burst.ogg")

local function create_back_gust(team, direction)
  local spell = backward_gust_builder:create_spell(team, direction)
  spell:set_facing(direction)
  spell:set_texture(GUST_TEXTURE)

  local animation = spell:animation()
  animation:load(GUST_ANIM_PATH)
  animation:set_state("GREEN")

  if direction == Direction.Right then
    spell:set_offset(8, 0)
  else
    spell:set_offset(-8, 0)
  end

  return spell
end

---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()

  local wind_gust_available = true

  soul_manager:create_form({
    element = Element.Wind,
    required_element = Element.Wind,
    folder_path = _folder_path,

    on_activate_func = function()
      local card_properties = CardProperties.from_package("BattleNetwork4.Class01.Standard.130")
      card_properties.prevent_time_freeze_counter = true
      card_properties.skip_time_freeze_intro = true

      local action = Action.from_card(player, card_properties)

      if action then
        player:queue_action(action)
      end

      local wind_plus_ten = AuxProp.new()
          :require_card_primary_element(Element.Wind)
          :increase_card_damage(10)
      player:add_aux_prop(wind_plus_ten)

      player:boost_augment("HubOS.Augments.IgnoreNegativeTileEffects", 1)
      player:boost_augment("HubOS.Augments.IgnoreHoles", 1)

      local close_component = player:create_component(Lifetime.CardSelectClose)
      close_component.on_update_func = function()
        wind_gust_available = true
      end

      return function()
        player:remove_aux_prop(wind_plus_ten)
        player:boost_augment("HubOS.Augments.IgnoreNegativeTileEffects", -1)
        player:boost_augment("HubOS.Augments.IgnoreHoles", -1)
        close_component:eject()
      end
    end,

    normal_attack_func = function()
      local props = CardProperties.from_package("BattleNetwork6.Class01.Standard.004")

      -- Customize the damage.
      props.damage = 5

      return Action.from_card(player, props)
    end,

    charged_attack_func = function()
      local props = CardProperties.from_package("BattleNetwork6.Class01.Standard.079")

      -- Customize the damage.
      props.damage = 50

      return Action.from_card(player, props)
    end,

    special_attack_func = function()
      local action = Action.new(player)
      action:set_lockout(ActionLockout.new_sequence())

      if not wind_gust_available then
        return action
      end

      local wait_step = action:create_step()
      local i = 0
      wait_step.on_update_func = function()
        i = i + 1

        if i == 10 then
          wait_step:complete_step()
        end
      end

      action.on_execute_func = function()
        wind_gust_available = false

        Resources.play_audio(GUST_SFX)

        local team = player:team()
        local direction = player:facing_away()

        local x = 1

        if direction == Direction.Left then
          x = Field.width() - 2
        end

        for y = 1, Field.height() - 2 do
          Field.spawn(create_back_gust(team, direction), x, y)
        end
      end

      return action
    end,
  })
end
