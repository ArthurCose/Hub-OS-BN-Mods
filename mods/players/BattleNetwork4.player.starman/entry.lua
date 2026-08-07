---@param player Entity
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")

function player_init(player)
    player:set_height(64.0)
	player:set_emotions_texture(Resources.load_texture("emotions.png"))
    player:load_emotions_animation("emotions.animation")
    player:set_emotion("DEFAULT")
	player:set_charge_position(4, -34)
	player:load_animation("battle.animation")
   local random_type = math.random(1, 3)
    if random_type == 3 then
         player:set_texture("battle2.png")
         player:set_name("StarMnSP")
    
    else
     
         player:set_texture("battle.png")
         
        
    end
	player:boost_augment("LDR100.SwitchDrives.Gambler", 1)
	player:boost_augment("BattleNetwork6.Program12.AirShoes", 1)
	player:ignore_negative_tile_effects(true)
	
	
    local base_animation_path = "battle.animation"
	local base_charge_color = Color.new(247, 214, 0, 255)


    --- emotions
    EmotionsLib.implement_supported_full(player)

    player:load_animation(base_animation_path)
   
    player:set_fully_charged_color(base_charge_color)
    player:set_charge_position(0, -20)

    -- attacks
    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end

     player.charged_attack_func = function()
      local card_props = CardProperties.from_package("BattleNetwork5.Class01.Standard.060")
      card_props.damage = player:attack_level() * 20 + 30
      return Action.from_card(player, card_props)

     end

    
end
