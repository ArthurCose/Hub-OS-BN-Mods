---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
local shared = require("../shared")
local beast_claw = require("../base_beast/beast_claw.lua")


---@param player Entity
---@param form PlayerForm
---@param base_animation_path string
return function(player, form, base_animation_path, beast_table)
  local wood_boost_aux_prop, status_guard_aux_prop

  shared.implement_form(player, form, {
      name = "thawk_beast",
      is_beast = true,
      folder_path = _folder_path,
      base_animation_path = base_animation_path,
      element = Element.Wood,
      charge_timing = { 120, 110, 100, 95, 90 },
      activate_callback = function()
        wood_boost_aux_prop = AuxProp.new()
            :require_card_primary_element(Element.Wood)
            :require_card_time_freeze(false)
            :require_charged_card()
            :increase_card_multiplier(1)
        player:add_aux_prop(wood_boost_aux_prop)

        local immunities = Hit.Freeze | Hit.Paralyze | Hit.Blind | Hit.Confuse | Hit.Root
        if Hit.Bubble then immunities = immunities | Hit.Bubble end
        status_guard_aux_prop = AuxProp.new()
            :declare_immunity(immunities)
        player:add_aux_prop(status_guard_aux_prop)
      end,
      deactivate_callback = function()
        player:remove_aux_prop(wood_boost_aux_prop)
        player:remove_aux_prop(status_guard_aux_prop)
      end
    },
    beast_table)

  form.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  --form.charged_attack_func = function()
  --  return
  --end

  form.calculate_card_charge_time_func = function(self, card_properties)
    if (card_properties.element == Element.Wood or card_properties.element == Element.None)
        and not card_properties.time_freeze and card_properties.can_boost then
      return 40 -- only charge nondim wood or null chips
    end
  end

  form.charged_card_func = function(self, card_properties)
    if card_properties.element == Element.None then -- can only charge null chips
      card_properties.damage = (player:attack_level() * 10) + 50
      return beast_claw(player, card_properties)
    end
    return Action.from_card(player, card_properties) -- to just use the chip normally owise
  end
end
