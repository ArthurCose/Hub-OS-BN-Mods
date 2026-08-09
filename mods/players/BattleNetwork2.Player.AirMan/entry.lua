---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local ball_texture = Resources.load_texture("tornado.png")
local ball_anim_path = "tornado.animation"
local sfx = bn_assets.load_audio("north_wind.ogg")

local frame_data = { { 1, 8 }, { 2, 2 }, { 3, 2 }, { 4, 15 } }

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

local function create_tornado(player, props)
    -- Set the spell to use your team
    local spell = Spell.new(player:team())

    -- Use the facing to stop the spell being backwards if used at the edge of your area
    local direction = player:facing()
    spell:set_facing(direction)

    -- Make it look like a fireball
    spell:set_texture(ball_texture)

    -- Set the hit properties
    spell:set_hit_props(props)

    -- Use layering to draw on top of enemies
    local sprite = spell:sprite()
    sprite:set_layer(-1)

    -- obtain and set up the animation so it knows how to draw
    -- instead of just using the entire sprite sheet
    local animation = spell:animation()
    animation:load(ball_anim_path)
    animation:set_state("")
    animation:set_playback(Playback.Loop)

    local buster_point = player:animation():get_point("BUSTER")
    spell:set_offset(spell:offset().x, -15)

    -- Need the field to spawn stuff

    -- Determine if we hit anything
    spell.on_update_func = function(spell)
        -- get the tile.
        -- do this sort of thing to avoid calling the same functions over and over.
        local spell_tile = spell:current_tile()
        -- deal damage.
        spell_tile:attack_entities(spell)

        -- Obtain the destination tile.
        local dest = spell:get_tile(spell:facing(), 1)

        if not dest then
            spell:delete()
        end

        --Slide to the next tile at 5 frames per tile. It's meant to be fast.
        spell:slide(dest, 10)
    end

    -- Play the audio from the global scope
    Resources.play_audio(sfx)

    return spell
end

function player_init(player)
    player:set_height(50)
    player:set_texture("battle.png")
    player:load_animation("battle.animation")

    skins:apply_on_input(player, function(alternate_index)
        if alternate_index == 1 then
            player:set_name("AirMan\u{e001}")
        end
    end)

    player:set_emotions_texture(Resources.load_texture("emotions.png"))
    player:load_emotions_animation("emotions.animation")
    player:set_emotion("NORMAL")
    player:boost_augment("BattleNetwork6.Program12.AirShoes", 1)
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
        local action = Action.new(player, "CHARACTER_THROW")
        action:override_animation_frames(frame_data)
        action.on_execute_func = function(self, user)
            local hit_props = HitProps.new(
                (5 + (user:attack_level() * 10)),
                Hit.Drag | Hit.flinch | Hit.Flash,
                Element.Wind,
                user:context(),
                Drag.new(user:facing(), Field.width())
            )

            self:on_anim_frame(2, function()
                local hilt = self:create_attachment("HILT")
                local hilt_sprite = hilt:sprite()
                hilt_sprite:set_texture(user:texture())
                hilt_sprite:set_layer(-2)
                hilt_sprite:use_root_shader(true)

                local hilt_anim = hilt:animation()
                hilt_anim:copy_from(user:animation())
                hilt_anim:set_state("HAND")
                local spell1 = create_tornado(player, hit_props)
                Field.spawn(spell1, player:get_tile(player:facing(), 1))
            end)
        end

        return action
    end

    local special_cd = 0
    player:create_component(Lifetime.ActiveBattle).on_update_func = function()
        if special_cd > 0 then special_cd = special_cd - 1 end
    end

    -- special attack
    player.special_attack_func = function()
        if special_cd > 0 then return end
        special_cd = 420
        local card_props = CardProperties.from_package("BattleNetwork4.Class01.Standard.130")

        return Action.from_card(player, card_props)
    end
end
