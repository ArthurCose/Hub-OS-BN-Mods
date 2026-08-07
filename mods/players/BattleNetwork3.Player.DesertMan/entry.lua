---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

function player_init(player)
  player:set_height(50)
  player:set_texture("battle.png")
  player:load_animation("battle.animation")

  skins:apply_on_input(player, function(alternate_index)
    if alternate_index == 1 then
      player:set_name("DesrtMn\u{e001}")
    end
  end)

  player:boost_augment("BattleNetwork3.Program07.SetSand", 1)
  player:ignore_negative_tile_effects(false)

  local emotions = EmotionsLib.implement_supported_full(player)
  emotions.synchro:set_ring_animation_state("BIG")

  local stab_aux_prop = AuxProp.new()
      :require_card_element(Element.Wind)
      :require_card_time_freeze(false)
      :increase_card_damage(10)
  player:add_aux_prop(stab_aux_prop)


  local sand_component = player:create_component(Lifetime.ActiveBattle)
  local time = 0
  local SAND_HEAL_INTERVAL = 20
  sand_component.on_update_func = function()
    if player:current_tile():state() ~= TileState.Sand then
      time = 0
      return
    end

    time = time + 1

    if time % SAND_HEAL_INTERVAL ~= 0 then
      return
    end

    local sand_heal_aux_prop = AuxProp.new()
        :recover_health(1)
        :once()
    player:add_aux_prop(sand_heal_aux_prop)
  end



  player.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  player.calculate_charge_time_func = function()
    return 75 - math.min(player:charge_level(), 5) * 5
  end

  player.charged_attack_func = function()
    local card_props = CardProperties.from_package("dev.delta.card.sandwhirl")
    card_props.damage = player:attack_level() * 20 + 30
    return Action.from_card(player, card_props)
  end
end
