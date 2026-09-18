---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
local shared = require("../shared")
local beast_claw = require("../beast_base/beast_claw.lua")

local RECOVER_TEXTURE = bn_assets.load_texture("recover.png")
local RECOVER_ANIMATION_PATH = bn_assets.fetch_animation_path("recover.animation")
local RECOVER_SFX = bn_assets.load_audio("recover.ogg")

---@param player Entity
---@param form PlayerForm
---@param base_animation_path string
return function(player, form, base_animation_path, beast_table)
  local aqua_charge_aux_prop, aqua_heal_aux_prop

  shared.implement_form(player, form, {
      name = "spout_beast",
      is_beast = true,
      folder_path = _folder_path,
      base_animation_path = base_animation_path,
      element = Element.Aqua,
      charge_timing = { 60, 50, 40, 30, 20 },
      activate_callback = function()
        aqua_charge_aux_prop = AuxProp.new()
            :require_card_primary_element(Element.Aqua)
            :require_card_time_freeze(false)
            :require_charged_card()
            :increase_card_multiplier(1)
        player:add_aux_prop(aqua_charge_aux_prop)

        aqua_heal_aux_prop = AuxProp.new()
            :require_card_primary_element(Element.Aqua)
            :require_card_time_freeze(false)
            :require_action(ActionType.Card)
            :update_context(function(context)
              player:set_health(player:health() + math.min(player:max_health() * 0.05, 50))
              Resources.play_audio(RECOVER_SFX)

              local artifact = Artifact.new()
              artifact:set_texture(RECOVER_TEXTURE)
              artifact:sprite():set_layer(-2)

              local artifact_anim = artifact:animation()
              artifact_anim:load(RECOVER_ANIMATION_PATH)
              artifact_anim:set_state("DEFAULT")
              artifact_anim:on_complete(function()
                artifact:delete()
              end)

              Field.spawn(artifact, player:current_tile())
              return context
            end)
        player:add_aux_prop(aqua_heal_aux_prop)
      end,

      deactivate_callback = function()
        player:remove_aux_prop(aqua_charge_aux_prop)
        player:remove_aux_prop(aqua_heal_aux_prop)
      end
    },
    beast_table)

  form.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  --form.charged_attack_func = function() return end

  form.calculate_card_charge_time_func = function(self, card_properties)
    if (card_properties.element == Element.Aqua or card_properties.element == Element.None)
        and not card_properties.time_freeze then
      return 40
    end -- Allow charging for non-dimming aqua and null chips
  end

  form.charged_card_func = function(self, card_properties)
    if card_properties.element == Element.None then -- FalzarClaw only for Null chips
      card_properties.damage = (player:attack_level() * 10) + 10
      return beast_claw(player, card_properties)
    end
    return Action.from_card(player, card_properties)
  end
end
