---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()

  soul_manager:create_form({
    element = Element.Aqua,
    required_element = Element.Aqua,
    folder_path = _folder_path,

    on_activate_func = function()
      local mult_up = AuxProp.new()
          :require_charged_card()
          :increase_card_multiplier(1)
      player:add_aux_prop(mult_up)

      return function()
        player:remove_aux_prop(mult_up)
      end
    end,

    calculate_charge_time_func = function()
      return player:calculate_default_charge_time() - 30
    end,

    charged_attack_func = function()
      -- use a card from dependencies
      local card_properties = CardProperties.from_package("BattleNetwork3.Class01.Standard.015.Bubbler")

      -- update damage
      card_properties.damage = 20

      -- update hitflags

      card_properties.hit_flags = Hit.Flinch | Hit.Flash

      -- return an action using the properties
      return Action.from_card(player, card_properties)
    end,

    calculate_card_charge_time_func = function(form, card_properties)
      if card_properties.time_freeze then
        return nil
      end

      if
          card_properties.element ~= Element.Aqua and
          card_properties.secondary_element ~= Element.Aqua
      then
        return nil
      end

      return 30
    end,

    charged_card_func = function(form, card_properties)
      return Action.from_card(player, card_properties)
    end,
  })
end
