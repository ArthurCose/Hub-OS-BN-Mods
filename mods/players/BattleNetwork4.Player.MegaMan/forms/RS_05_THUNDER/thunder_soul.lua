local stun_context = function(context)
  context.flags = context.flags & ~Hit.mutual_exclusions_for(Hit.Paralyze) | Hit.Paralyze
  context.status_durations[Hit.Paralyze] = 40

  return context
end

---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()

  soul_manager:create_form({
    element = Element.Elec,
    required_element = Element.Elec,
    folder_path = _folder_path,

    on_activate_func = function()
      local add_paralysis_null = AuxProp.new()
          :require_card_time_freeze(false)
          :require_card_primary_element(Element.None)
          :require_card_hit_flags_absent(Hit.Paralyze)
          :update_context(function(context)
            return stun_context(context)
          end)
      player:add_aux_prop(add_paralysis_null)

      local add_paralysis_elec = AuxProp.new()
          :require_card_time_freeze(false)
          :require_card_element(Element.Elec)
          :require_card_hit_flags_absent(Hit.Paralyze)
          :update_context(function(context)
            return stun_context(context)
          end)
      player:add_aux_prop(add_paralysis_elec)

      return function()
        player:remove_aux_prop(add_paralysis_null)
        player:remove_aux_prop(add_paralysis_elec)
      end
    end,

    calculate_charge_time_func = function(self)
      return player:calculate_default_charge_time() + 30
    end,

    charged_attack_func = function()
      local props = CardProperties.from_package("BattleNetwork4.HiddenAbility.ZapRing")
      return Action.from_card(player, props)
    end
  })
end
