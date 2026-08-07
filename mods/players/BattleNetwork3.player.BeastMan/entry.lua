---@diagnostic disable: unused-local
local bn_assets = require("BattleNetwork.Assets")
local CARD_CHARGE_TIME = 60

---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")

---@type PanelStepLib
local PanelStepLib = require("dev.konstinople.library.panel_step")

local panel_step = PanelStepLib.new_panel_step()


function player_init(player)
  player:set_height(73)
  player:load_animation("battle.animation")
  local random_type = math.random(1, 3)
    
    if random_type == 3 then
        
         player:set_texture("battle2.png")
         player:set_name("BeastMnSP")
    else
     
         player:set_texture("battle.png")
       
    end
  player:load_emotions_animation("emotions.animation")
  player:set_emotion("NORMAL")

    local emotions = EmotionsLib.implement_supported_full(player)
    emotions.synchro:set_ring_animation_state("BIG")

  
 
	
	
  player.normal_attack_func = function()
      return Buster.new(player, false, player:attack_level())
  end
	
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
  
  
  player.charged_attack_func = function()
      local card_props = CardProperties.from_package("BattleNetwork6.Class01.Standard.071")
      card_props.damage = player:attack_level() * 15+20
      return Action.from_card(player, card_props)
  end
end
