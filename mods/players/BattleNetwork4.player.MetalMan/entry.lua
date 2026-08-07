---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type PanelStepLib
local PanelStepLib = require("dev.konstinople.library.panel_step")

---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")


local PANEL_DESTRUCTION_AUDIO = bn_assets.load_audio("paneldamage.ogg")
local PANEL_HIT_AUDIO = bn_assets.load_audio("gaia_hammer.ogg")
local SWAP_SFX = Resources.load_audio("swap_sound.ogg")

-- Charge timing, in frames. Final time = base - min(charge_level, 5) * per_level.
-- FORM1 defaults: 130f at CHARGE lv0, 80f at lv5.
-- FORM2 defaults: 85f at CHARGE lv0, 60f at lv5.
local CHARGE_CONFIG = {
    FORM1 = { base = 130, per_level = 10 },
    FORM2 = { base = 90, per_level = 9 },
}

-- Chip charge time in frames (Break, boostable, non-timefreeze cards).
local CARD_CHARGE_TIME = 60

local panel_step = PanelStepLib.new_panel_step()
panel_step:set_return_frame(60)

-- the lock on
local same_row_lock_on = function(user)
    local facing = user:facing()
    local user_tile = user:current_tile()
    local user_x = user_tile:x()
    local user_y = user_tile:y()

    local enemies = Field.find_nearest_characters(user, function(entity)
        if not entity:hittable() or entity:is_team(user) then
            return false
        end

        local tile = entity:current_tile()

        if tile:y() ~= user_y then
            return false
        end


        if user:facing() == Direction.Left then
            return tile:x() < user_x
        else
            return tile:x() > user_x
        end
    end)

    if #enemies > 0 then
        return enemies[1]:current_tile():get_tile(user:facing_away(), 1)
    end

    return user:get_tile(facing)
end
panel_step:set_dest_func(same_row_lock_on)

local skins = SkinsLib.new_skins()
skins:add_skin({ palette = Resources.load_texture("palette2.png") })
---@param player Entity
function player_init(player)
    player:set_height(70.0)
    player:set_texture("battle.png")
    player:set_palette("palette1.png")
    player:load_animation("battle.animation")

    skins:apply_on_input(player, function(alternate_index)
        if alternate_index == 1 then
            player:set_name("MetalM\u{e001}")
        end
    end)

    player:set_emotions_texture(Resources.load_texture("emotions.png"))
    player:load_emotions_animation("emotions.animation")
    player:set_emotion("NORMAL")

    local emotions = EmotionsLib.implement_supported_full(player)
    emotions.synchro:set_ring_animation_state("BIG")

    player:set_charge_position(0, -40)

    -- innate super armor
    player:add_aux_prop(AuxProp.new():declare_immunity(Hit.Flinch))
    player:ignore_negative_tile_effects()

    -- swap button: toggle between FORM1 (Metal Fist) and FORM2 (Metal Blade)
    local current_mode = "FORM1"
    local swap_locked = false

    local special_button = player:create_special_button()
    special_button:set_texture(Resources.load_texture("button.png"))
    special_button:set_preview_texture(Resources.load_texture("button_preview.png"))
    special_button:set_description("Switch Charge Mode")

    local button_anim = special_button:animation()
    button_anim:load(_folder_path .. "button.animation")
    button_anim:set_state("DEFAULT")

    local preview_anim = special_button:preview_animation()
    preview_anim:load(_folder_path .. "button_preview.animation")
    preview_anim:set_state("DEFAULT")

    special_button.use_func = function()
        if swap_locked then return false end
        swap_locked = true
        local lock_timer = 0
        local lock_comp = player:create_component(Lifetime.Scene)
        lock_comp.on_update_func = function()
            lock_timer = lock_timer + 1
            if lock_timer >= 30 then
                swap_locked = false
                lock_comp:eject()
            end
        end

        if current_mode == "FORM1" then
            current_mode = "FORM2"
            preview_anim:set_state("DEFAULT2")
        else
            current_mode = "FORM1"
            preview_anim:set_state("DEFAULT")
        end

        -- white screen flash (local only, HUD-based so it works during card select)
        local flash_node = Hud:create_node()
        local is_local = player:is_local()

        if is_local then
            Resources.play_audio(SWAP_SFX, AudioBehavior.Default)
            flash_node:set_texture(Resources.load_texture("pixel.png"))
            flash_node:set_color_mode(ColorMode.Add)
            flash_node:set_color(Color.new(255, 255, 255, 255))
            flash_node:set_size(240, 160)
        end

        local flash_alpha = 255
        local scene_comp = player:create_component(Lifetime.Scene)
        scene_comp.on_update_func = function()
            flash_alpha = flash_alpha - 20
            if flash_alpha <= 0 then
                Hud:remove_node(flash_node)
                scene_comp:eject()
                return
            end
            flash_node:set_color_mode(ColorMode.Add)
            flash_node:set_color(Color.new(255, 255, 255, flash_alpha))
        end

        return true
    end

    -- buster attacks
    player.calculate_charge_time_func = function()
        local cfg = CHARGE_CONFIG[current_mode]
        return cfg.base - math.min(player:charge_level(), 5) * cfg.per_level
    end

    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end
    -- charged attack
    player.charged_attack_func = function()
        -- FORM2: Metal Blade
        if current_mode == "FORM2" then
            local card_props = CardProperties.from_package("BattleNetwork4.card.player.MetalBlade")
            card_props.damage = player:attack_level() * 20
            return Action.from_card(player, card_props)
        end

        local action = Action.new(player, "METAL_FIST_COMPLETE")

        action.on_execute_func = function()
            local facing = player:facing()
            local tile = player:get_tile(facing, 1)

            ---@type Entity?
            local spell
            local can_spell_attack = false

            if tile then
                spell = Spell.new(player:team())
                spell:set_tile_highlight(Highlight.Flash)
                spell:set_hit_props(
                    HitProps.new(
                        20 * player:attack_level() + 90,
                        Hit.PierceGuard | Hit.PierceGround | Hit.Flinch | Hit.Flash,
                        Element.Break,
                        player:context(),
                        Drag.none
                    )
                )

                spell.on_update_func = function(self)
                    if can_spell_attack == true then self:attack_tile() end
                end

                Field.spawn(spell, tile)
            end

            action:on_anim_frame(4, function()
                can_spell_attack = true

                if spell then
                    spell:set_tile_highlight(Highlight.Solid)
                end

                if tile then
                    if tile:can_set_state(TileState.Broken) then
                        tile:set_state(TileState.Broken)
                        Resources.play_audio(PANEL_DESTRUCTION_AUDIO)
                    elseif tile:can_set_state(TileState.Cracked) then
                        tile:set_state(TileState.Cracked)
                        Resources.play_audio(PANEL_DESTRUCTION_AUDIO)
                    end
                end

                Resources.play_audio(PANEL_HIT_AUDIO)
                Field.shake(4, 8)
            end)

            action.on_action_end_func = function()
                if spell then
                    spell:erase()
                end
            end
        end

        -- avoid using panel_step when we don't need it
        -- prevents red ghosts from spawning on top of us
        local target_tile = same_row_lock_on(player)

        if not target_tile or target_tile == player:current_tile() then
            return action
        end

        return panel_step:wrap_action(action)
    end

    -- Chip Charge: Break chips deal X2 damage
    player:add_aux_prop(AuxProp.new():require_charged_card():increase_card_multiplier(1))

    player.calculate_card_charge_time_func = function(_, card)
        if not card.time_freeze and card.element == Element.Break and card.can_boost then
            return CARD_CHARGE_TIME
        end
    end

    player.charged_card_func = function(self, card)
        return Action.from_card(self, card)
    end
end
