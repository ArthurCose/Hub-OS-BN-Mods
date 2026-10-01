---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")


function player_init(player)
    player:set_height(40)
    player:load_animation("battle.animation")
    player:set_texture("battle.png")
    player:set_emotions_texture(Resources.load_texture("emotions.png"))
    player:load_emotions_animation("emotions.animation")
    player:set_emotion("DEFAULT")
    --- emotions
    EmotionsLib.implement_supported_full(player)

    local ICON_TEXTURE = Resources.load_texture("misc/supp_up.png")
    local ICON_ANIM = "misc/supp_up.animation"
    local MINI_TEXTURE = Resources.load_texture("misc/mini.png")
    local MINI_ANIM = "misc/mini.animation"
    local norm_cs = require("misc/cann.lua")
    local rng = 0
    local special = 0

    local supp_icon
    local supp_anim
    local overlay_update = player:create_component(Lifetime.Scene)
    local emo = player:emotion_node()
    overlay_update.on_update_func = function()
        if not supp_icon then
            supp_icon = emo:create_node()
            supp_icon:set_texture(ICON_TEXTURE)
            supp_icon:set_layer(-1)
            supp_icon:set_visible(true)
            supp_icon:set_offset(0, 19)

            if supp_icon.use_parent_shader then supp_icon:use_parent_shader(false) end
            if supp_icon.use_root_shader then supp_icon:use_root_shader(false) end

            supp_anim = Animation.new(ICON_ANIM)
            supp_anim:set_playback(Playback.Loop)
            supp_anim:set_state("DEFAULT")
            supp_anim:apply(supp_icon)
        end
        if special == 0 then
            supp_anim:set_state("DEFAULT")
            supp_anim:apply(supp_icon)
        else
            supp_anim:set_state("DOWN")
            supp_anim:apply(supp_icon)
        end
    end

    local function create_projectile(player, tile)
        local spell = Spell.new(player:team())
        spell:set_facing(player:facing())
        spell:set_hit_props(HitProps.new(player:attack_level(), Hit.NoCounter, Element.None, player:context()))
        spell:set_texture(MINI_TEXTURE)

        -- Use layering to draw on top of enemies
        local sprite = spell:sprite()
        sprite:set_layer(-1)

        -- obtain and set up the animatino so it knows how to draw
        -- instead of just using the entire sprite sheet
        local animation = spell:animation()
        animation:load(MINI_ANIM)
        animation:set_state("DEFAULT")

        local origin = player:sprite():origin()
        local fire_x = origin.x * 0.5
        local fire_y = -player:height() * 0.6

        spell:set_offset(fire_x, fire_y)

        local slide = 9 - math.min(5, player:rapid_level())

        -- Determine if we hit anything
        spell.on_update_func = function(self)
            -- deal damage.
            spell:attack_tile()

            -- If the tile is an edge and we're moving, say goodbye
            if spell:current_tile():is_edge() then
                self:delete()
            end

            -- Obtain the destination tile.
            local dest = self:get_tile(spell:facing(), 1)

            -- Only slide if we haven't hit anything yet
            --Slide to the next tile at 5 frames per tile. It's meant to be fast.
            self:slide(dest, slide)
        end

        spell.on_collision_func = function(self, other)
            spell:delete()
        end

        spell.on_delete_func = function(self)
            self:erase()
        end

        Field.spawn(spell, tile)
    end

    --Passives
    -- Null Chips deal 25% more damage
    local stab_aux_prop = AuxProp.new()
        :require_card_primary_element(Element.None)
        :increase_card_multiplier(0.25)
    player:add_aux_prop(stab_aux_prop)

    -- 33% chance to shoot a small blast with your buster shot for 1.5x attack. Speed scales with speed
    player.normal_attack_func = function()
        rng = math.random(1, 3)
        if rng == 3 then
            create_projectile(player, player:current_tile())
        end
        return Buster.new(player, false, player:attack_level())
    end

    player.charged_attack_func = function()
        local hit_props = HitProps.new(
            65 + math.min(5, player:attack_level()) * 15,
            Hit.Flinch | Hit.Flash,
            Element.None,
            player:context()
        )
        return norm_cs(player, hit_props)
    end

    -- Special Once per turn summon a random support
    player:create_component(Lifetime.ActiveBattle).on_update_func = function()
        if special > 0 then special = special - 1 end
    end

    player.special_attack_func = function()
        if special == 0 then
            local card_props = CardProperties.from_package("LDR100.card.plyr.24.NormSupp")
            special = 900
            return Action.from_card(player, card_props)
        end
    end
end
