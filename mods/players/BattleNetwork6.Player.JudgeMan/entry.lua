---@diagnostic disable: unused-local
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

---@param player Entity
function player_init(player)
  player:set_height(80)
  player:set_texture("battle.png")
  player:load_animation("battle.animation")

  skins:apply_on_input(player, function(alternate_index)
    if alternate_index == 1 then
      player:set_name("JudgeMn\u{e001}")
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
    -- 1. 宣告一個空的卡片屬性變數，用來承接接下來被抽中的晶片
    local card_props

    -- 2. 核心隨機引擎：產生 1、2、3 其中一個整數
    local random_type = math.random(1, 3)

    if random_type == 1 then
      -- 【第一種：火塔模式】 載入火塔晶片的 package 路徑
      card_props = CardProperties.from_package("BattleNetwork6.Class01.Standard.127")
      -- 這裡可以依你的 Balancing 需求，自由微調火塔的傷害係數
      card_props.damage = player:attack_level() * 20 + 50
    elseif random_type == 2 then
      -- 【第二種：水塔模式】 載入水塔晶片的 package 路徑
      card_props = CardProperties.from_package("BattleNetwork6.Class01.Standard.027")
      -- 假設你想讓水塔傷害低一點但附帶狀態，可以把基底傷害調成 +30
      card_props.damage = player:attack_level() * 20 + 30
    else
      -- 【第三種：原創招式/兔環模式】 載入第三種晶片路徑
      card_props = CardProperties.from_package("BattleNetwork6.Class01.Standard.021")
      -- 微調第三種技能的傷害
      card_props.damage = player:attack_level() * 15 + 40
    end

    -- 3. 完美封裝回傳：不論抽到哪一張卡，最後統一由 Action 丟出去執行
    return Action.from_card(player, card_props)
  end
end
