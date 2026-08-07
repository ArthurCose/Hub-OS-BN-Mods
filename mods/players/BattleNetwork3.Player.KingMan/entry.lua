---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

function player_init(player)
    player:set_height(73)
    player:set_texture("battle.png")
    player:load_animation("battle.animation")

    skins:apply_on_input(player, function(alternate_index)
        if alternate_index == 1 then
            player:set_name("KingMan\u{e001}")
        end
    end)

    local emotions = EmotionsLib.implement_supported_full(player)
    emotions.synchro:set_ring_animation_state("BIG")

    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end


    -- 在函數外面架設一個影子冷卻開關，並記錄上一次成功施放的時間
    local last_pawn_spawn_time = 0

    -- 1. 初始化一個狀態開關（只要釋放過步兵就鎖死）
    if player.pawn_is_active == nil then
        player.pawn_is_active = false
    end

    player.charged_attack_func = function()
        local card_props = CardProperties.from_package("BattleNetwork3.Class02.Mega.002")
        card_props.damage = player:attack_level() * 20 + 30
        return Action.from_card(player, card_props)
    end


    local special_cd = 0
    player:create_component(Lifetime.ActiveBattle).on_update_func = function()
        if special_cd > 0 then special_cd = special_cd - 1 end
    end

    -- special attack
    player.special_attack_func = function()
        if special_cd > 0 then return end
        special_cd = 1536
        local card_props = CardProperties.from_package("BattleNetwork3.Class01.Standard.124.Pawn")
        card_props.damage = player:attack_level() * 20 + 30
        return Action.from_card(player, card_props)
    end
end
