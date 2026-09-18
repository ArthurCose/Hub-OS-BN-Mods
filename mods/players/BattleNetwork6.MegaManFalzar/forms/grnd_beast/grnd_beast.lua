---@type BattleNetwork.FallingRock
local FallingRockLib = require("BattleNetwork.FallingRock")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
local shared = require("../shared")
local beast_claw = require("../beast_base/beast_claw.lua")

local DRILL_TEXTURE = bn_assets.load_texture("drill_arm.png")
local DRILL_ANIMATION_PATH = bn_assets.fetch_animation_path("drill_arm.animation")
local DRILL_SFX = bn_assets.load_audio("drillarm3.ogg")

---@param player Entity
---@param form PlayerForm
---@param base_animation_path string
return function(player, form, base_animation_path, beast_table)
  local break_boost_aux_prop
  local rock_aux_prop

  shared.implement_form(player, form, {
      name = "grnd_beast",
      is_beast = true,
      is_base_beast = false,
      folder_path = _folder_path,
      base_animation_path = base_animation_path,
      element = Element.Break,
      charge_timing = { 100, 90, 80, 75, 70 },
      activate_callback = function()
        break_boost_aux_prop = AuxProp.new()
            :require_card_primary_element(Element.Break)
            :require_card_time_freeze(false)
            :increase_card_damage(10)
        player:add_aux_prop(break_boost_aux_prop)

        rock_aux_prop = AuxProp.new()
            :require_card_primary_element(Element.Break)
            :require_card_time_freeze(false)
            :require_charged_card()
            :require_action(ActionType.Card)
            :update_context(function(context)
              local hit_props =
                  HitProps.new(
                    20 * player:attack_level() + 30,
                    Hit.Flinch,
                    Element.Break
                  )

              FallingRockLib.spawn_falling_rocks(player:team(), 3, hit_props)
              Field.shake(3, 40)

              return context
            end)
        player:add_aux_prop(rock_aux_prop)

        player:boost_augment("BattleNetwork6.Program01.SuperArmor", 1)
      end,
      deactivate_callback = function()
        player:remove_aux_prop(break_boost_aux_prop)
        player:remove_aux_prop(rock_aux_prop)
        player:boost_augment("BattleNetwork6.Program01.SuperArmor", -1)
      end
    },
    beast_table)

  form.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  --form.charged_attack_func = function() return end

  form.calculate_card_charge_time_func = function(self, card_properties)
    if (card_properties.element == Element.Break or card_properties.element == Element.None)
        and not card_properties.time_freeze then
      return 60
    end -- Allow charging for non-dimming break and null chips
  end

  form.charged_card_func = function(self, card_properties)
    if card_properties.element == Element.None then -- FalzarClaw only for Null chips
      card_properties.damage = (player:attack_level() * 20) + 90
      return beast_claw(player, card_properties)
    end
    return Action.from_card(player, card_properties)
  end
end
