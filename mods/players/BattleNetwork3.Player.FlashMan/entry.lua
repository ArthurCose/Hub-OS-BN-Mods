---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

local CARD_CHARGE_TIME = 60

function player_init(player)
  player:set_height(70)
  player:set_texture("battle.png")
  player:load_animation("battle.animation")

  skins:apply_on_input(player, function(alternate_index)
    if alternate_index == 1 then
      player:set_name("FlashMn\u{e001}")
    end
  end)

  local emotions = EmotionsLib.implement_supported_full(player)
  emotions.synchro:set_ring_animation_state("BIG")


  local stab_aux_prop = AuxProp.new()
      :require_card_element(Element.Elec)
      :require_card_time_freeze(false)
      :increase_card_damage(30)
  player:add_aux_prop(stab_aux_prop)


  player.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  player.calculate_charge_time_func = function()
    return 75 - math.min(player:charge_level(), 5) * 5
  end

  player.charged_attack_func = function(self)
    local card_properties = CardProperties.from_package("dev.delta.card.sparkarm")
    card_properties.damage = 20 + math.min(player:attack_level(), 5) * 20
    return Action.from_card(self, card_properties)
  end

  player.calculate_card_charge_time_func = function(_, card)
    if not card.time_freeze and card.element == Element.Elec and card.can_boost then
      return CARD_CHARGE_TIME
    end
  end

  player.charged_card_func = function(self)
    local card_properties = CardProperties.from_package("BattleNetwork6.Class01.Standard.062.FlashBomb1")
    card_properties.damage = 20 + math.min(player:attack_level(), 5) * 20
    return Action.from_card(self, card_properties)
  end
end
