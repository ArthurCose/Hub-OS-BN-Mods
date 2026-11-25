local create_version_selector = require("./version_selector")
local create_soul_manager = require("./forms/soul_manager")

local impl_aqua_soul = require("./forms/BM_01_AQUA/aqua_soul")
local impl_number_soul = require("./forms/BM_02_NUMBER/number_soul")
local impl_metal_soul = require("./forms/BM_03_METAL/metal_soul")
local impl_wood_soul = require("./forms/BM_04_WOOD/wood_soul")
local impl_junk_soul = require("./forms/BM_05_JUNK/junk_soul")
local impl_blues_soul = require("./forms/BM_06_BLUES/blues_soul")

local impl_fire_soul = require("./forms/RS_01_FIRE/fire_soul")
local impl_guts_soul = require("./forms/RS_02_GUTS/guts_soul")
local impl_roll_soul = require("./forms/RS_03_ROLL/roll_soul")
local impl_wind_soul = require("./forms/RS_04_WIND/wind_soul")
local impl_thunder_soul = require("./forms/RS_05_THUNDER/thunder_soul")
local impl_search_soul = require("./forms/RS_06_SEARCH/search_soul")

local BUTTON_TEXTURE = Resources.load_texture("button.png")
local BUTTON_ANIM_PATH = "button.animation"
local BUTTON_PREVIEW_TEXTURE = Resources.load_texture("soul_unison_preview.png")

---@param player Entity
function player_init(player)
    player:set_texture("battle.png")
    player:load_animation("battle.animation")
    player:set_charge_position(0, -20)
    player:set_height(38.0)

    player:boost_augment("BattleNetwork4.DarkChipSlots", 1)

    -- Attack functions
    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end

    player.charged_attack_func = function()
        return Buster.new(player, true, player:attack_level() * 10)
    end

    -- megaman version and soul selection
    local version_button = player:create_special_button()
    version_button:set_texture(BUTTON_TEXTURE)
    version_button:set_preview_texture(BUTTON_PREVIEW_TEXTURE)

    local version_button_animation = version_button:animation()
    version_button_animation:load(BUTTON_ANIM_PATH)

    local soul_choice_component = player:create_component(Lifetime.Scene)
    soul_choice_component.on_update_func = function(self)
        if player:staged_items_confirmed() then return end

        if player:input_has(Input.Pressed.Special) then
            if version_button_animation:state() == "SELECT_RS" then
                version_button_animation:set_state("SELECT_BM")
            else
                version_button_animation:set_state("SELECT_RS")
            end
        end
    end

    create_version_selector(version_button, { "SELECT_RS", "SELECT_BM" }, function(selected_state)
        version_button:delete()
        soul_choice_component:eject()

        local soul_manager = create_soul_manager(player)

        if selected_state == "SELECT_BM" then
            impl_aqua_soul(soul_manager)
            impl_number_soul(soul_manager)
            impl_metal_soul(soul_manager)
            impl_wood_soul(soul_manager)
            impl_junk_soul(soul_manager)
            impl_blues_soul(soul_manager)
        elseif selected_state == "SELECT_RS" then
            impl_fire_soul(soul_manager)
            impl_guts_soul(soul_manager)
            impl_roll_soul(soul_manager)
            impl_wind_soul(soul_manager)
            impl_thunder_soul(soul_manager)
            impl_search_soul(soul_manager)
        end
    end)
end
