---@diagnostic disable: unused-local
local bn_assets = require("BattleNetwork.Assets")
local CARD_CHARGE_TIME = 60
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")


function player_init(player)
    player:set_height(73)
    player:load_animation("battle.animation")
    local random_type = math.random(1, 3)
    
    if random_type == 3 then
        
         player:set_texture("battle2.png")
         player:set_name("JapnMnSP")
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
         
        else
     
         return
       
    end
   
   
      
  end
  

		
end
