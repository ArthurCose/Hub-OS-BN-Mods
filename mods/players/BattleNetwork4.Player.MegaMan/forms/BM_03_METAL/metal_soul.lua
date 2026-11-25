---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()

  soul_manager:create_form({
    element = Element.None,
    required_element = Element.Break,
    folder_path = _folder_path,

    on_activate_func = function()
      local mult_up = AuxProp.new()
          :require_charged_card()
          :increase_card_multiplier(1)
      player:add_aux_prop(mult_up)

      local charged_cards_pierce_guards = AuxProp.new()
          :require_charged_card()
          :update_context(function(context)
            context.flags = context.flags & ~Hit.mutual_exclusions_for(Hit.PierceGuard) | Hit.PierceGuard
            return context
          end)
      player:add_aux_prop(charged_cards_pierce_guards)

      return function()
        player:remove_aux_prop(mult_up)
        player:remove_aux_prop(charged_cards_pierce_guards)
      end
    end,

    charged_attack_func = function()
      local action = Action.new(player, "CHARACTER_SPECIAL")

      action.on_execute_func = function()
        local facing = player:facing()
        local tile = player:get_tile(facing, 1)

        if not tile then
          return
        end

        local spell = Spell.new(player:team())
        spell:set_tile_highlight(Highlight.Flash)
        spell:set_hit_props(
          HitProps.new(
            150,
            Hit.PierceGuard | Hit.PierceGround | Hit.Drag | Hit.NoCounter,
            Element.None,
            Element.Break,
            player:context(),
            Drag.new(facing, 1)
          )
        )
        local can_spell_attack = false

        spell.on_update_func = function(self)
          if can_spell_attack == true then self:attack_tile() end
        end

        action:on_anim_frame(4, function()
          can_spell_attack = true
          Field.shake(4, 8)

          spell:set_tile_highlight(Highlight.Solid)
        end)

        action.on_action_end_func = function()
          spell:erase()
        end

        Field.spawn(spell, tile)
      end

      return action
    end,

    calculate_card_charge_time_func = function(form, card_properties)
      if card_properties.time_freeze then
        return nil
      end

      if
          card_properties.element ~= Element.Break and
          card_properties.secondary_element ~= Element.Break
      then
        return nil
      end

      return 60
    end,

    charged_card_func = function(form, card_properties)
      return Action.from_card(player, card_properties)
    end,
  })
end
