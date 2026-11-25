---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()

  soul_manager:create_form({
    element = Element.Wood,
    required_element = Element.Wood,
    folder_path = _folder_path,

    on_activate_func = function()
      local status_guard = AuxProp.new()
          :declare_immunity(Hit.ailments())
      player:add_aux_prop(status_guard)

      local can_update_gaia = true

      local gaia_component = player:create_component(Lifetime.Battle)
      gaia_component.on_update_func = function()
        if can_update_gaia == false then return end

        local card_list = player:field_cards()
        if #card_list < 2 then return end

        for i = 1, #card_list, 1 do
          local card = player:field_card(i)
          if card == nil then return end
          if card.element ~= Element.Wood or not card.can_boost or card.time_freeze then return end

          local next_card = player:field_card(i + 1)
          if next_card == nil then return end
          if next_card.element ~= Element.None then return end
          if next_card.secondary_element ~= Element.None then return end
          if next_card.damage < 1 then return end
          if next_card.card_class ~= CardClass.Standard then return end

          card.damage = card.damage + next_card.damage
          player:set_field_card(i, card)
          player:remove_field_card(i + 1)
        end

        can_update_gaia = false
      end

      local gaia_reset_component = player:create_component(Lifetime.CardSelectClose)
      gaia_reset_component.on_update_func = function()
        can_update_gaia = true
      end

      return function()
        player:remove_aux_prop(status_guard)

        gaia_component:eject()
        gaia_reset_component:eject()
      end
    end,

    charged_attack_func = function()
      local card_properties = CardProperties.from_package("BattleNetwork6.Class01.Standard.053")
      card_properties.element = Element.Wood
      card_properties.damage = 20
      card_properties.hit_flags = card_properties.hit_flags & Hit.NoCounter

      return Action.from_card(player, card_properties)
    end
  })
end
