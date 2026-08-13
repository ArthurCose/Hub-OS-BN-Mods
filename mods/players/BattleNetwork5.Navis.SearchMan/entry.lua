---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

---@param player Entity
function player_init(player)
    player:set_name("Searchman")
    player:set_height(52.0)
    player:set_texture("battle.png")
    player:load_animation("battle.animation")
    player:set_charge_position(0, -30)
    player:set_fully_charged_color(Color.new(0, 128, 0, 255))
    player:boost_augment("BattleNetwork6.Program14.ChipShuffle", 1)

    skins:apply_on_input(player, function(alternate_index)
        if alternate_index == 1 then
            player:set_name("SrchMn\u{e001}")
        end
    end)

    -- emotions
    EmotionsLib.implement_supported_full(player)

    local cursor = nil

    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end

    player.calculate_charge_time_func = function(self)
        return player:calculate_default_charge_time() + 30
    end

    player.charged_attack_func = function()
        local enemy_filter = function(character)
            return character:team() ~= player:team() and character:hittable()
        end

        --Find an enemy to attack.
        local enemy_list = Field.find_nearest_characters(player, enemy_filter)

        --If no foe exists, use a regular buster attack
        if #enemy_list == 0 then return Buster.new(player, false, player:attack_level() * 10) end

        local action = Action.new(player, "RIFLE FIRE")

        action.on_execute_func = function(self, user)
            -- Assign the cursor to the player for later erasure
            cursor = create_cursor(player)

            -- Play the sound.
            Resources.play_audio(Resources.load_audio("BN5_Lockon.ogg"))

            local target = enemy_list[1]
            local tile = target:current_tile()

            -- Spawn the cursor.
            Field.spawn(cursor, target:current_tile())

            -- Hit Props are necessary to deal damage.
            -- In order - the damage dealt, the hit flags to use, the element, a player context to determine who used the attack, and what kind of drag to inflict.
            -- This attack deals a base of 10 damage per hit, and then adds 2 per player Buster Level.
            -- It flinches enemies, which is disabled by Super Armor if they have it.
            -- It also pierces Invisible, such as the flashing status from being hit by some attacks, or using the Invisible chip.
            -- But it has Retain Intangible, so that it won't remove Flashing or Invisible on hit.
            -- It also doesn't inflict any Drag - a type of forced movement.
            local damage_props = HitProps.new(
                10 + (player:attack_level() * 2),
                Hit.Flinch | Hit.PierceInvis | Hit.RetainIntangible,
                Element.None,
                player:context(),
                Drag.None
            )

            local gun = Resources.load_audio("gun.ogg")

            --This feels silly, but it works, so what's really silly here?
            --In the Searchman animation file I cloned the firing frames.
            --So from frames 2 to 10 there's just him shooting.
            --Which means every even frame (2, 4, 6, 8, 10) I need to spawn a bullet.
            --Thus, I can loop over starting at frame 2 and spawn the shot instead of repeating code.
            for i = 2, 10, 2 do
                self:on_anim_frame(i, function()
                    --Play the gun sound.
                    Resources.play_audio(gun)
                    --If the target exists, spawn the hitbox. We don't want to spawn it otherwise.
                    --That's because the hitbox will linger and hit something else.
                    if not target:deleted() then
                        --Make it our team.
                        local hitbox = Hitbox.new(user:team())
                        --Use the props.
                        hitbox:set_hit_props(damage_props)
                        --Spawn it!
                        Field.spawn(hitbox, tile)
                    end
                end)
            end

            action.on_action_end_func = function(self)
                if cursor == nil then return end

                cursor:erase() --Erase the cursor if interrupted or action finishes
            end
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
        special_cd = 200
        local card_props = CardProperties.from_package("BattleNetwork4.Class05.Secret.010")
        card_props.damage = player:attack_level() * 20 + 5
        return Action.from_card(player, card_props)
    end
end

function create_cursor(player)
    local cursor = Spell.new(player:team())
    cursor:set_texture(Resources.load_texture("cursor.png"))
    local anim = cursor:animation()
    anim:load("cursor.animation")
    cursor:sprite():set_layer(-5)
    cursor:set_offset(0, -10)
    anim:set_state("0")
    anim:apply(cursor:sprite())
    anim:set_playback(Playback.Loop)
    return cursor
end
