local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")

---@type BombLib
local BombLib = require("dev.konstinople.library.bomb")

local PILLS_TEXTURE = Resources.load_texture("pills.png")
local PILLS_ANIM = "pills.animation"
local SHADOW = bn_assets.load_texture("bomb_shadow.png")

local bomb = BombLib.new_bomb()
bomb:set_bomb_texture(PILLS_TEXTURE)
bomb:set_bomb_animation_path(_folder_path .. "pills.animation")
bomb:set_bomb_animation_state("DEFAULT")
bomb:set_bomb_shadow(SHADOW)
bomb:set_execute_sfx(bn_assets.load_audio("lob_bomb.ogg"))

local BOOM_TEXTURE = bn_assets.load_texture("bn4_spell_explosion.png")
local BOOM_ANIM_PATH = bn_assets.fetch_animation_path("bn4_spell_explosion.animation")
local BOOM_SOUND = bn_assets.load_audio("fireball.ogg")

---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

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
            player:set_name("Meddy\u{e001}")
        end
    end)


    local special = true



    player:set_charge_position(0, -20)

    -- implement emotions
    EmotionsLib.implement_supported_full(player)

    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end

    local function explode(player, spawn_tile, rng)
        if not spawn_tile or spawn_tile:is_edge() then return end

        local boom = Spell.new(player:team())
        boom:set_facing(player:facing())
        local hit_props = HitProps.new(45 + math.min(5, player:attack_level()) * 15, Hit.Flinch | Hit.Flash, Element
            .None,
            player:context())
        -- 50% chance of an effect
        --local rng = math.random(1, 42)
        if rng >= 37 then
            hit_props.flags = Hit.Flinch
        elseif rng >= 33 then
            hit_props.flags = Hit.Flash | Hit.Flinch | Hit.Confuse
            hit_props.status_durations[Hit.Confuse] = 180
        elseif rng >= 29 then
            hit_props.flags = Hit.Flash | Hit.Flinch | Hit.Blind
            hit_props.status_durations[Hit.Blind] = 180
        elseif rng >= 26 then
            hit_props.flags = Hit.Flinch | Hit.Root
        elseif rng >= 23 then
            hit_props.flags = Hit.Flinch | Hit.Paralyze
        elseif rng >= 21 then
            hit_props.flags = Hit.Flinch | Hit.BattleHPBug
        end
        boom:set_hit_props(hit_props)
        boom:set_texture(BOOM_TEXTURE)

        local boom_anim = boom:animation()
        boom_anim:load(BOOM_ANIM_PATH)
        boom_anim:set_state("DEFAULT")

        boom_anim:on_complete(function()
            boom:delete()
            boom:erase()
        end)

        local attacking = true
        boom_anim:on_frame(10, function()
            attacking = false
        end)

        boom.on_update_func = function(self)
            if attacking then
                self:attack_tile()
            end
        end

        Resources.play_audio(BOOM_SOUND, AudioBehavior.NoOverlap)

        -- spawn the boom
        Field.spawn(boom, spawn_tile)
    end

    local function pill_attack(player, tile, angle)
        if not tile or not tile:is_walkable() then return end

        -- 50% chance of an effect
        local rng = math.random(1, 42)

        -- create spell
        local spell = Spell.new(player:team())
        -- spawn explosions
        spell:set_facing(player:facing())
        spell:set_hit_props(HitProps.new(0, Hit.None, Element.None, player:context()))
        spell:set_texture(PILLS_TEXTURE)
        spell:set_shadow(SHADOW)

        local spell_animation = spell:animation()
        spell_animation:load(PILLS_ANIM)
        if angle == 1 then
            spell_animation:set_state("VERT")
        elseif angle == 2 then
            spell_animation:set_state("HORIZ")
        elseif angle == 3 then
            spell_animation:set_state("DIAG")
        else
            spell_animation:set_state("DIAG_DOWN")
        end

        spell_animation:on_complete(function()
            explode(player, spell:current_tile(), rng)
            if angle == 1 then
                explode(player, spell:get_tile(Direction.Up, 1), rng)
                explode(player, spell:get_tile(Direction.Down, 1), rng)
            elseif angle == 2 then
                explode(player, spell:get_tile(spell:facing(), 1), rng)
                explode(player, spell:get_tile(spell:facing_away(), 1), rng)
            elseif angle == 3 then
                explode(player, spell:get_tile(Direction.Up, 1):get_tile(spell:facing(), 1), rng)
                explode(player, spell:get_tile(Direction.Down, 1):get_tile(spell:facing_away(), 1), rng)
            else
                explode(player, spell:get_tile(Direction.Up, 1):get_tile(spell:facing_away(), 1), rng)
                explode(player, spell:get_tile(Direction.Down, 1):get_tile(spell:facing(), 1), rng)
            end
            spell:delete()
        end)

        spell.on_update_func = function()
            spell:attack_tile()
        end

        spell.on_collision_func = function(self, other)
            explode(player, spell:current_tile(), rng)
            if angle == 1 then
                explode(player, spell:get_tile(Direction.Up, 1), rng)
                explode(player, spell:get_tile(Direction.Down, 1), rng)
            elseif angle == 2 then
                explode(player, spell:get_tile(spell:facing(), 1), rng)
                explode(player, spell:get_tile(spell:facing_away(), 1), rng)
            elseif angle == 3 then
                explode(player, spell:get_tile(Direction.Up, 1):get_tile(spell:facing(), 1), rng)
                explode(player, spell:get_tile(Direction.Down, 1):get_tile(spell:facing_away(), 1), rng)
            else
                explode(player, spell:get_tile(Direction.Up, 1):get_tile(spell:facing_away(), 1), rng)
                explode(player, spell:get_tile(Direction.Down, 1):get_tile(spell:facing(), 1), rng)
            end
            spell:delete()
        end

        Field.spawn(spell, tile)
    end

    -- Charge time 85f - 65f
    player.calculate_charge_time_func = function(player) return 90 - player:charge_level() * 5 end

    player.charged_attack_func = function()
        local setup_action = Action.new(player)

        setup_action.on_execute_func = function()
            local angle = 1
            -- component to read input and update the angle
            local component = player:create_component(Lifetime.ActiveBattle)

            component.on_update_func = function()
                -- handle perspective
                local left_input = Input.Held.Left
                local right_input = Input.Held.Right

                if player:team() == Team.Blue then
                    left_input, right_input = right_input, left_input
                end

                if player:facing() == Direction.Left then
                    left_input, right_input = right_input, left_input
                end

                if player:input_has(left_input) then
                    component:eject()
                elseif player:input_has(right_input) then
                    angle = 2
                    component:eject()
                elseif player:input_has(Input.Held.Up) then
                    angle = 3
                    component:eject()
                elseif player:input_has(Input.Held.Down) then
                    angle = 4
                    component:eject()
                end
            end

            local bomb_action = bomb:create_action(player, function(tile)
                if not tile or not tile:is_walkable() then
                    return
                end

                -- spawn pill
                pill_attack(player, tile, angle)
            end)

            bomb_action:on_end(function()
                component:eject()
            end)

            player:queue_action(bomb_action)
        end

        return setup_action
    end

    -- Special Once per turn shoot Bad Medicine
    player.special_attack_func = function()
        if special then
            local card_props = CardProperties.from_package("LDR100.card.stnd.14.BadMedcn")
            card_props.damage = 50 + player:attack_level() * 10
            -- Needed so it doesnt inherit the usual properties
            card_props.hit_flags = (card_props.hit_flags | Hit.NoCounter | Hit.VirusLDR) & ~Hit.Flash
            card_props.status_durations[Hit.VirusLDR] = 300
            special = false
            return Action.from_card(player, card_props)
        end
    end

    local pill_component = player:create_component(Lifetime.CardSelectOpen)

    local pill_list = {
        -- BN accurate chances for meddy soul:
        -- { range = 4,  wound_range = 3,  id = "BattleNetwork5.Medicine.Yellow" },
        -- { range = 8,  wound_range = 6,  id = "BattleNetwork5.Medicine.Black" },
        -- { range = 13, wound_range = 9,  id = "BattleNetwork6.Class01.Standard.192" },
        -- { range = 14, wound_range = 10, id = "BattleNetwork5.Medicine.Purple" },
        -- { range = 16, wound_range = 16, id = "BattleNetwork5.Medicine.Pink" }

        -- Custom chances:
        { range = 4,  wound_range = 3,  id = "BattleNetwork5.Medicine.Yellow" },
        { range = 8,  wound_range = 8,  id = "BattleNetwork5.Medicine.Black" },
        { range = 13, wound_range = 10, id = "BattleNetwork6.Class01.Standard.192" },
        { range = 16, wound_range = 14, id = "BattleNetwork5.Medicine.Purple" },
        { range = 16, wound_range = 16, id = "BattleNetwork5.Medicine.Pink" }
    }

    local function get_random_pill(is_wounded)
        local number = math.random(1, 16)
        for _, value in ipairs(pill_list) do
            local range
            if is_wounded then range = value.wound_range else range = value.range end
            if number <= range then
                return value.id
            end
        end
    end

    pill_component.on_update_func = function(self)
        -- This first variable handles the reset of her special button
        special = true
        local is_wounded = false
        if player:health() <= math.floor(player:max_health() / 2) then is_wounded = true end

        for i = 1, 2 do
            local id = get_random_pill(is_wounded)
            local card_props = CardProperties.from_package(id, "*")
            player:set_fixed_card(card_props, i)
        end
    end
end
