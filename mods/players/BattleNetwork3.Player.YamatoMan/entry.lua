---@diagnostic disable: unused-local
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

local CARD_CHARGE_TIME = 60

function player_init(player)
  player:set_height(73)
  player:set_texture("battle.png")
  player:load_animation("battle.animation")
  local random_type = math.random(1, 3)

  skins:apply_on_input(player, function(alternate_index)
    if alternate_index == 1 then
      player:set_name("JapnMan\u{e001}")
    end
  end)

  local emotions = EmotionsLib.implement_supported_full(player)
  emotions.synchro:set_ring_animation_state("BIG")

  player.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  player.calculate_charge_time_func = function()
    return 75 - math.min(player:charge_level(), 5) * 5
  end

  player.charged_attack_func = function()
    local card_props = CardProperties.from_package("SF3.Class01.Standard.020.02.Illegal.SwordFighter1")
    card_props.damage = player:attack_level() * 20 + 40
    return Action.from_card(player, card_props)
  end

  player.special_attack_func = function()
    local random_type = math.random(1, 20)

    if random_type == 20 then
      local card_props = CardProperties.from_package("BattleNetwork6.Class03.Giga.004.Falzar.HubBatch")

      return Action.from_card(player, card_props)
    end
  end
end
