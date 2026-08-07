---@diagnostic disable: unused-local
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

local CARD_CHARGE_TIME = 90

function player_init(player)
    player:set_height(70)
    player:load_animation("battle.animation")
    player:set_texture("battle.png")

    skins:apply_on_input(player, function(alternate_index)
        if alternate_index == 1 then
            player:set_name("ElemMan\u{e001}")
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
        local random_type = math.random(1, 4)

        if random_type == 1 then
            -- 【第一種：火塔模式】 載入火塔晶片的 package 路徑
            card_props = CardProperties.from_package("BattleNetwork4.Class01.Standard.027")
            -- 這裡可以依你的 Balancing 需求，自由微調火塔的傷害係數
            card_props.damage = player:attack_level() * 20 + 40
        elseif random_type == 2 then
            -- 【第二種：水塔模式】 載入水塔晶片的 package 路徑
            card_props = CardProperties.from_package("BattleNetwork6.Class01.Standard.053")
            -- 假設你想讓水塔傷害低一點但附帶狀態，可以把基底傷害調成 +30
            card_props.damage = player:attack_level() * 20 + 5
        elseif random_type == 3 then
            -- 【第二種：水塔模式】 載入水塔晶片的 package 路徑
            card_props = CardProperties.from_package("BattleNetwork1.Class01.Standard.028.WoodTower")
            -- 假設你想讓水塔傷害低一點但附帶狀態，可以把基底傷害調成 +30
            card_props.damage = player:attack_level() * 20 + 50
        elseif random_type == 4 then
            -- 【第二種：水塔模式】 載入水塔晶片的 package 路徑
            card_props = CardProperties.from_package("BattleNetwork6.Class01.Standard.029.Thunder")
            -- 假設你想讓水塔傷害低一點但附帶狀態，可以把基底傷害調成 +30
            card_props.damage = player:attack_level() * 20 + 40
        end

        -- 3. 完美封裝回傳：不論抽到哪一張卡，最後統一由 Action 丟出去執行
        return Action.from_card(player, card_props)
    end

    player:add_aux_prop(AuxProp.new():require_charged_card():increase_card_multiplier(1))

    player.calculate_card_charge_time_func = function(_, card)
        if not card.time_freeze and card.element == Element.Wind and card.can_boost then
            return CARD_CHARGE_TIME
        end
    end



    player.charged_card_func = function(self, card)
        return Action.from_card(self, card)
    end

    local special_cd = 0
    player:create_component(Lifetime.ActiveBattle).on_update_func = function()
        if special_cd > 0 then special_cd = special_cd - 1 end
    end

    -- special attack
    player.special_attack_func = function()
        if special_cd > 0 then return end
        special_cd = 420
        local card_props = CardProperties.from_package("BattleNetwork6.Class01.Standard.111.Meteors")
        -- 假設你想讓水塔傷害低一點但附帶狀態，可以把基底傷害調成 +30
        card_props.damage = player:attack_level() * 20 + 5

        return Action.from_card(player, card_props)
    end
end
