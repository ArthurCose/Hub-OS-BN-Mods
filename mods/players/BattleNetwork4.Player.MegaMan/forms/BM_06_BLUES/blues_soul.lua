local bn_assets = require("BattleNetwork.Assets")

---@type PanelStepLib
local PanelStepLib = require("dev.konstinople.library.panel_step")

local panel_step = PanelStepLib.new_panel_step()

---@type ShieldLib
local ShieldLib = require("dev.konstinople.library.shield")

local shield_impact_sfx = bn_assets.load_audio("guard.ogg")
local shield = ShieldLib.new_shield()
shield:set_execute_sfx(bn_assets.load_audio("shield&reflect.ogg"))
shield:set_shield_texture(bn_assets.load_texture("shield.png"))
shield:set_shield_animation_path(bn_assets.fetch_animation_path("shield.animation"))
shield:set_shield_animation_state("REFLECT_RED")
shield:set_impact_texture(bn_assets.load_texture("shield_impact.png"))
shield:set_impact_animation_path(bn_assets.fetch_animation_path("shield_impact.animation"))
shield:set_duration(63)

local shield_reflect = ShieldLib.new_reflect()
shield_reflect:set_attack_texture(bn_assets.load_texture("bn6_hit_effects.png"))
shield_reflect:set_attack_animation_path(bn_assets.fetch_animation_path("bn6_hit_effects.animation"))
shield_reflect:set_attack_animation_state("CHARGED_SHOT")

---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()
  local shield_cooldown = 0

  soul_manager:create_form({
    element = Element.None,
    required_element = Element.Sword,
    folder_path = _folder_path,

    on_activate_func = function()
      local mult_up = AuxProp.new()
          :require_charged_card()
          :increase_card_multiplier(1)
      player:add_aux_prop(mult_up)

      local swords_cannot_flash = AuxProp.new()
          :require_card_hit_flags(Hit.Flash)
          :require_card_element(Element.Sword)
          :require_card_time_freeze(false)
          :update_context(function(context)
            context.flags = context.flags & ~Hit.Flash
            context.status_durations[Hit.Flash] = 0
            return context
          end)
      player:add_aux_prop(swords_cannot_flash)

      local cooldown_component = player:create_component(Lifetime.ActiveBattle)
      cooldown_component.on_update_func = function()
        if shield_cooldown > 0 then
          shield_cooldown = shield_cooldown - 1
        end
      end

      return function()
        player:remove_aux_prop(mult_up)
        player:remove_aux_prop(swords_cannot_flash)

        cooldown_component:eject()
      end
    end,

    charged_attack_func = function()
      local card_properties = CardProperties.from_package("BattleNetwork6.Class01.Standard.071")
      card_properties.hit_flags = card_properties.hit_flags & Hit.NoCounter
      return Action.from_card(player, card_properties)
    end,

    special_attack_func = function()
      if shield_cooldown > 0 then
        local action = Action.new(player)
        action:set_lockout(ActionLockout.new_sequence())
        return action
      end

      shield_cooldown = 40 + shield:duration()

      local shield_hit = false
      local action = shield:create_action(player, function()
        Resources.play_audio(shield_impact_sfx)

        if not shield_hit then
          shield_hit = true
          shield_reflect:spawn_spell(player, 50)
        end
      end)

      return action
    end,

    calculate_card_charge_time_func = function(form, card_properties)
      if card_properties.time_freeze then
        return nil
      end

      if
          card_properties.element ~= Element.Sword and
          card_properties.secondary_element ~= Element.Sword
      then
        return nil
      end

      return 40
    end,

    charged_card_func = function(form, card)
      local action = Action.from_card(player, card)

      if action then
        return panel_step:wrap_action(action)
      end
    end,
  })
end
