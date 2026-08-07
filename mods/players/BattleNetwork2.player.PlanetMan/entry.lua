local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")

local CARD_CHARGE_TIME = 90

---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ palette = Resources.load_texture("palette2.png") })




---@param player Entity
function player_init(player)
  player:set_height(70.0)
  player:set_texture("battle.png")
  player:set_palette("palette1.png")
  player:load_animation("battle.animation")

  skins:apply_on_input(player, function(alternate_index)
    if alternate_index == 1 then
      player:set_name("plnetM\u{e001}")
    end
  end)


  --non-charge chip boosts
  local stab_aux_prop = AuxProp.new()
      :require_card_element(Element.Fire)
      :require_card_time_freeze(false)
      :increase_card_damage(20)
  player:add_aux_prop(stab_aux_prop)

  local stab_aux_prop = AuxProp.new()
      :require_card_element(Element.Aqua)
      :require_card_time_freeze(false)
      :increase_card_damage(20)
  player:add_aux_prop(stab_aux_prop)

  local stab_aux_prop = AuxProp.new()
      :require_card_element(Element.Elec)
      :require_card_time_freeze(false)
      :increase_card_damage(20)
  player:add_aux_prop(stab_aux_prop)

  -- emotions
  EmotionsLib.implement_supported_full(player)

  --attacks
  player.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  player.calculate_charge_time_func = function()
    return 90 - math.min(player:charge_level(), 5) * 5
  end

  player.charged_attack_func = function(self)
    local card_properties = CardProperties.from_package("BattleNetwork2.card.player.SeekPlanet")
    card_properties.damage = 20 + math.min(player:attack_level(), 5) * 20
    return Action.from_card(self, card_properties)
  end

  -- x2 chip charge
  player:add_aux_prop(AuxProp.new():require_charged_card():increase_card_multiplier(1))

  player.calculate_card_charge_time_func = function(_, card)
    if not card.time_freeze and card.element == Element.Wood and card.can_boost then
      return CARD_CHARGE_TIME
    end
  end

  player.charged_card_func = function(self, card)
    return Action.from_card(self, card)
  end
end
