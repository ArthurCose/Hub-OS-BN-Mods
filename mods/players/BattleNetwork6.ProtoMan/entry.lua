local bn_assets = require("BattleNetwork.Assets")
---@type PanelStepLib
local PanelStepLib = require("dev.konstinople.library.panel_step")
---@type ShieldLib
local ShieldLib = require("dev.konstinople.library.shield")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")

local panel_step = PanelStepLib.new_panel_step()

local shield_impact_sfx = bn_assets.load_audio("guard.ogg")
local shield = ShieldLib.new_shield()
shield:set_execute_sfx(bn_assets.load_audio("shield&reflect.ogg"))
shield:set_impact_texture(bn_assets.load_texture("shield_impact.png"))
shield:set_impact_animation_path(bn_assets.fetch_animation_path("shield_impact.animation"))
shield:set_duration(21)

local shield_reflect = ShieldLib.new_reflect()
shield_reflect:set_attack_texture(bn_assets.load_texture("bn6_hit_effects.png"))
shield_reflect:set_attack_animation_path(bn_assets.fetch_animation_path("bn6_hit_effects.animation"))
shield_reflect:set_attack_animation_state("CHARGED_SHOT")

local FIXED_CARD_ID = "BattleNetwork6.Class06.Fixed.006"

---@param player Entity
function player_init(player)
  player:set_height(47.0)
  player:load_animation("battle.animation")
  player:set_texture(Resources.load_texture("battle.png"))

  player.normal_attack_func = function(self)
    return Buster.new(self, false, player:attack_level())
  end

  player.calculate_charge_time_func = function()
    -- 10-30
    return 35 - math.min(player:charge_level(), 5) * 5
  end

  player.charged_attack_func = function(self)
    local card_properties = CardProperties.from_package("BattleNetwork6.Class01.Standard.071")
    card_properties.damage = 60 + math.min(player:attack_level(), 5) * 20
    return Action.from_card(self, card_properties)
  end

  -- shield
  local shield_cooldown = 0

  local component = player:create_component(Lifetime.ActiveBattle)
  component.on_update_func = function()
    if shield_cooldown > 0 then
      shield_cooldown = shield_cooldown - 1
    end
  end

  player.special_attack_func = function()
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

    action:on_end(function()
      shield_hit = false
    end)

    return action
  end

  -- 2x sword chips
  player:add_aux_prop(AuxProp.new():require_charged_card():increase_card_multiplier(1))

  player.calculate_card_charge_time_func = function(self, card)
    local can_charge = not card.time_freeze and
        (card.element == Element.Sword or card.secondary_element == Element.Sword) and
        card.package_id ~= FIXED_CARD_ID

    if not can_charge then
      return
    end

    return 50
  end

  player.charged_card_func = function(self, card)
    local action = Action.from_card(self, card)

    if action then
      return panel_step:wrap_action(action)
    end
  end

  -- fixed card
  local card = CardProperties.from_package(FIXED_CARD_ID, "B")
  player:set_fixed_card(card)

  -- emotions
  EmotionsLib.implement_supported_full(player)
end
