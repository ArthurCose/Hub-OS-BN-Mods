---@param player Entity
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")

---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ palette = Resources.load_texture("palette2.png") })




---@param player Entity
function player_init(player)
    player:set_height(52.0)
    player:set_emotions_texture(Resources.load_texture("emotions.png"))
    player:load_emotions_animation("emotions.animation")
    player:set_emotion("DEFAULT")
    player:set_texture("battle.png")
    player:set_palette("palette1.png")
    player:load_animation("battle.animation")

    skins:apply_on_input(player, function(alternate_index)
        if alternate_index == 1 then
            player:set_name("JunkMn\u{e001}")
        end
    end)


    local base_animation_path = "battle.animation"
    local base_charge_color = Color.new(57, 198, 243, 255)
    local immunities = Hit.Flinch
    player:add_aux_prop(AuxProp.new():declare_immunity(immunities))

    --- emotions
    EmotionsLib.implement_supported_full(player)
    local immunities = Hit.Flinch

    player:load_animation(base_animation_path)
    player:set_fully_charged_color(base_charge_color)
    player:set_charge_position(0, -20)

    -- attacks
    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end

    player.charged_attack_func = function()
        local card_props = CardProperties.from_package("BattleNetwork6.Class01.Standard.089")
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
        special_cd = 600
        local card_props = CardProperties.from_package("BattleNetwork5.Class02.Mega.007.Poltergeist")
        card_props.damage = player:attack_level() * 20 + 100
        return Action.from_card(player, card_props)
    end

    local component = player:create_component(Lifetime.CardSelectOpen)
    component.on_update_func = function()
        used = false
    end
end
