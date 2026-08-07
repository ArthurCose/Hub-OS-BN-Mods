---@diagnostic disable: unused-local
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")


function player_init(player)
  player:set_height(73)
  player:load_animation("battle.animation")
 local random_type = math.random(1, 3)
    
    if random_type == 3 then
        
         player:set_texture("battle2.png")
         player:set_name("ColorMnSP")
    else
     
         player:set_texture("battle.png")
       
    end
  player:set_emotions_texture(Resources.load_texture("emotions.png"))
    player:load_emotions_animation("emotions.animation")
    player:set_emotion("NORMAL")

    local emotions = EmotionsLib.implement_supported_full(player)
    emotions.synchro:set_ring_animation_state("BIG")


 local stab_aux_prop = AuxProp.new()
      :require_card_element(Element.Fire)
      :require_card_time_freeze(false)
      :increase_card_damage(30)
  player:add_aux_prop(stab_aux_prop)
      
 local stab_aux_prop = AuxProp.new()
      :require_card_element(Element.Aqua)
      :require_card_time_freeze(false)
      :increase_card_damage(30)
  player:add_aux_prop(stab_aux_prop)
      

	
	
  player.normal_attack_func = function()
      return Buster.new(player, false, player:attack_level())
  end
	
  player.calculate_charge_time_func = function()
    
    return 75 - math.min(player:charge_level(), 5) * 5

  end
  
  player.charged_attack_func = function()
    -- 1. 宣告一個空的卡片屬性變數，用來承接接下來被抽中的晶片
    local card_props
    
    -- 2. 核心隨機引擎：產生 1、2、3 其中一個整數
    local random_type = math.random(1, 2)
    
    if random_type == 1 then
        -- 【第一種：火塔模式】 載入火塔晶片的 package 路徑
        card_props = CardProperties.from_package("BattleNetwork1.Class01.Standard.027.AquaTower")
        -- 這裡可以依你的 Balancing 需求，自由微調火塔的傷害係數
        card_props.damage = player:attack_level() * 20 + 50 

    elseif random_type == 2 then
        -- 【第二種：水塔模式】 載入水塔晶片的 package 路徑
        card_props = CardProperties.from_package("BattleNetwork1.Class01.Standard.026.FireTower")
        -- 假設你想讓水塔傷害低一點但附帶狀態，可以把基底傷害調成 +30
        card_props.damage = player:attack_level() * 20 + 30 

    
    end
    
    -- 3. 完美封裝回傳：不論抽到哪一張卡，最後統一由 Action 丟出去執行
    return Action.from_card(player, card_props)
  end

		
end
