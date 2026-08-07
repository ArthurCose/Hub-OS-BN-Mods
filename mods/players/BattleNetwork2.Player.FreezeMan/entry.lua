---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

local CARD_CHARGE_TIME = 70

function player_init(player)
    player:set_height(68)
    player:set_texture("battle.png")
    player:load_animation("battle.animation")

    skins:apply_on_input(player, function(alternate_index)
        if alternate_index == 1 then
            player:set_name("FreezMn\u{e001}")
        end
    end)

    player:set_emotions_texture(Resources.load_texture("emotions.png"))
    player:load_emotions_animation("emotions.animation")
    player:set_emotion("NORMAL")
    player:boost_augment("BattleNetwork6.Program11.FloatShoes", 1)
    player:ignore_negative_tile_effects(true)

    local emotions = EmotionsLib.implement_supported_full(player)
    emotions.synchro:set_ring_animation_state("BIG")

    local stab_aux_prop = AuxProp.new()
        :require_card_element(Element.Wind)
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
        local card_props = CardProperties.from_package("BattleNetwork2.Chip.252.FreezBom")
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
        special_cd = 1024
        local card_props = CardProperties.from_package("Tim.chip.mega.06.GlacialRain")

        return Action.from_card(player, card_props)
    end

    player.calculate_card_charge_time_func = function(_, card)
        if not card.time_freeze and card.element == Element.Aqua and card.can_boost then
            return CARD_CHARGE_TIME
        end
    end

    player.charged_card_func = function(self, card)
        return Action.from_card(self, card)
    end
end
