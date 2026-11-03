---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

local bn_assets = require("BattleNetwork.Assets")

---@type BombLib
local BombLib = require("dev.konstinople.library.bomb")

local BOMB_TEXT = bn_assets.load_texture("bomb.png")
local BOMB_ANIM = bn_assets.fetch_animation_path("bomb.animation")
local THROW_SFX = bn_assets.load_audio("lob_bomb.ogg")

local bomb = BombLib.new_bomb()
bomb:set_bomb_texture(BOMB_TEXT)
bomb:set_bomb_animation_path(BOMB_ANIM)
bomb:set_bomb_shadow(bn_assets.load_texture("bomb_shadow.png"))
bomb:set_execute_sfx(THROW_SFX)

---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")

local ICON_TEXTURE = Resources.load_texture("supp_up.png")
local ICON_ANIM = "supp_up.animation"

local EXPLOSION_TEXTURE = bn_assets.load_texture("bn4_spell_explosion.png")
local EXPLOSION_ANIMATION_PATH = bn_assets.fetch_animation_path("bn4_spell_explosion.animation")
local PANEL_SFX = bn_assets.load_audio("explosion_defeatedmob.ogg")

---@param player Entity
function player_init(player)
    player:set_height(39.0)
    player:set_texture(Resources.load_texture("battle.png"))
    player:load_animation("battle.animation")
    player:set_fully_charged_color(Color.new(57, 198, 243, 255))
    player:set_charge_position(0, -20)
    player:set_emotions_texture(Resources.load_texture("emotions.png"))
    player:load_emotions_animation("emotions.animation")
    player:set_emotion("DEFAULT")
    local red_eyes_overlay

    skins:apply_on_input(player, function(alternate_index)
        if alternate_index == 1 then
            player:set_name("HeelShadow")
            red_eyes_overlay = player:create_sync_node()
            red_eyes_overlay:sprite():set_texture(Resources.load_texture("red_heel_eyes.png"))
            red_eyes_overlay:animation():copy_from(player:animation())
            red_eyes_overlay:animation():set_state("CHARACTER_IDLE")
        end
    end)

    --- emotions
    EmotionsLib.implement_supported_full(player)

    -- Gain SummonerMount.
    player:boost_augment("dev.GladeWoodsgrove.SwitchDrives.SummonerMount", 1)

    local cheer = 1
    local plus = false
    local big = false
    local sumn = 0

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
        if sumn == 0 then
            supp_anim:set_state("DEFAULT")
            supp_anim:apply(supp_icon)
        else
            supp_anim:set_state("DOWN")
            supp_anim:apply(supp_icon)
        end
    end

    ---@param team Team
    ---@param tile? Tile
    local function spawn_explosion(team, props, tile)
        if not tile or tile:is_edge() then
            return
        end

        local spell = Spell.new(team)
        spell:set_hit_props(props)
        spell:set_texture(EXPLOSION_TEXTURE)

        local spell_animation = spell:animation()
        spell_animation:load(EXPLOSION_ANIMATION_PATH)
        spell_animation:set_state("DEFAULT")
        spell_animation:on_complete(function() spell:erase() end)

        spell.on_spawn_func = function(self)
            self:attack_tile()
        end
        Field.spawn(spell, tile)
    end

    local function spawn_bomb(player, plusB)
        local team = player:team()
        local target_tile = player:get_tile(player:facing(), 3)

        local hit_props = HitProps.new(25 + player:attack_level() * 10, Hit.Flinch| Hit.PierceGround, Element.None,
            player:context())

        -- start invisible
        local explosion = Spell.new(player:team())
        explosion:set_facing(player:facing())
        explosion:set_texture(BOMB_TEXT)
        explosion:set_shadow(Shadow.Small)

        -- Use layering to draw on top of enemies
        local sprite = explosion:sprite()
        sprite:set_layer(-1)

        -- obtain and set up the animatino so it knows how to draw
        -- instead of just using the entire sprite sheet
        local animation = explosion:animation()
        animation:load(BOMB_ANIM)
        animation:set_state("DEFAULT")

        local air_duration = 40
        local start_x = 0
        local start_elevation = 20
        local timer = 0
        local landed = true
        local function update_offset()
            local progress = timer / air_duration
            explosion:set_elevation(start_elevation * (1 - progress))
            explosion:set_offset(start_x * (1 - progress), 0)
        end

        update_offset()

        explosion:jump(target_tile, 50, air_duration)

        explosion.on_update_func = function(self)
            local elevation = explosion:elevation()
            if elevation > 0 then
                timer = timer + 1
                update_offset()
                return
            end
            if landed and target_tile:is_walkable() then
                Resources.play_audio(PANEL_SFX)

                if plusB then
                    spawn_explosion(team, hit_props, target_tile)
                    spawn_explosion(team, hit_props, target_tile:get_tile(Direction.Up, 1))
                    spawn_explosion(team, hit_props, target_tile:get_tile(Direction.Down, 1))
                    spawn_explosion(team, hit_props, target_tile:get_tile(Direction.Left, 1))
                    spawn_explosion(team, hit_props, target_tile:get_tile(Direction.Right, 1))
                else
                    spawn_explosion(team, hit_props, target_tile)
                    spawn_explosion(team, hit_props, target_tile:get_tile(Direction.Up, 1))
                    spawn_explosion(team, hit_props, target_tile:get_tile(Direction.Down, 1))
                end
                landed = false
            end
            explosion:erase()
        end

        Resources.play_audio(THROW_SFX, AudioBehavior.NoOverlap)
        -- spawn the explosion
        Field.spawn(explosion, player:current_tile())
    end

    ---@param player Entity
    local function bomb_act(player, size)
        local team = player:team()
        return bomb:create_action(player, function(tile)
            if not tile or not tile:is_walkable() then
                return
            end

            Resources.play_audio(PANEL_SFX)

            local hit_props = HitProps.new(50 + player:attack_level() * 15, Hit.Flinch | Hit.PierceGround, Element.None,
                player:context())
            if size == 2 then
                hit_props.damage = 75 + player:attack_level() * 15
            elseif size == 3 then
                hit_props.damage = 100 + player:attack_level() * 15
            end

            -- spawn explosions
            if size == 1 then
                spawn_explosion(team, hit_props, tile)
                spawn_explosion(team, hit_props, tile:get_tile(Direction.Up, 1))
                spawn_explosion(team, hit_props, tile:get_tile(Direction.Down, 1))
            elseif size == 2 then
                spawn_explosion(team, hit_props, tile)
                spawn_explosion(team, hit_props, tile:get_tile(Direction.Up, 1))
                spawn_explosion(team, hit_props, tile:get_tile(Direction.Down, 1))
                spawn_explosion(team, hit_props, tile:get_tile(Direction.Left, 1))
                spawn_explosion(team, hit_props, tile:get_tile(Direction.Right, 1))
            elseif size == 3 then
                spawn_explosion(team, hit_props, tile)
                spawn_explosion(team, hit_props, tile:get_tile(Direction.Up, 1))
                spawn_explosion(team, hit_props, tile:get_tile(Direction.Down, 1))
                spawn_explosion(team, hit_props, tile:get_tile(Direction.Left, 1))
                spawn_explosion(team, hit_props, tile:get_tile(Direction.Right, 1))
                spawn_explosion(team, hit_props, tile:get_tile(Direction.UpLeft, 1))
                spawn_explosion(team, hit_props, tile:get_tile(Direction.UpRight, 1))
                spawn_explosion(team, hit_props, tile:get_tile(Direction.DownLeft, 1))
                spawn_explosion(team, hit_props, tile:get_tile(Direction.DownRight, 1))
            end
        end)
    end

    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end

    player.calculate_charge_time_func = function() return 85 - player:charge_level() * 5 end

    player.charged_attack_func = function()
        if big then
            big = false
            return player:queue_action(bomb_act(player, 3))
        elseif plus then
            plus = false
            return player:queue_action(bomb_act(player, 2))
        else
            return player:queue_action(bomb_act(player, 1))
        end
    end

    -- Passive Cheer handling
    player:create_component(Lifetime.CardSelectOpen).on_update_func = function()
        cheer = 1
        sumn = math.max(0, sumn - 1)
    end

    player.special_attack_func = function()
        if cheer == 1 then
            -- Gain chip damage plus 10
            local cheer_boost = AuxProp.new()
                :require_card_damage(Compare.GE, 1)
                :increase_card_damage(10)
                :once()
            player:add_aux_prop(cheer_boost)

            -- Every player on your team gains chip damage plus 5. Not yourself
            Field.find_players(function(playr)
                if player:team() ~= Team.Other and playr:team() == player:team() and playr:id() ~= player:id() then
                    local cheer_boost2 = AuxProp.new()
                        :require_card_damage(Compare.GE, 1)
                        :increase_card_damage(5)
                        :once()
                    player:add_aux_prop(cheer_boost2)
                end
                return false
            end)

            cheer = cheer + 1
        elseif cheer == 2 then
            -- Gain reduce incoming damage by 10
            local sturdy_prop = AuxProp.new()
                :decrease_total_damage("10")
                :once()
            player:add_aux_prop(sturdy_prop)

            -- Every player on your team reduces incoming damage by 5. Not yourself
            Field.find_players(function(playr)
                if player:team() ~= Team.Other and playr:team() == player:team() and playr:id() ~= player:id() then
                    local sturdy2_prop = AuxProp.new()
                        :decrease_total_damage("5")
                        :once()
                    player:add_aux_prop(sturdy2_prop)
                end
                return false
            end)

            cheer = cheer + 1
        elseif cheer == 3 then
            -- Makes your next CS a PlusBomb.
            plus = true

            -- Other players except yourself gain a LilBomb on using their CS.
            Field.find_players(function(playr)
                if player:team() ~= Team.Other and playr:team() == player:team() and playr:id() ~= player:id() then
                    local pew_prop = AuxProp.new()
                        :require_action(ActionType.Charged)
                        :intercept_action(function(action)
                            spawn_bomb(player, false)
                            return action
                        end)
                        :once()
                    player:add_aux_prop(pew_prop)
                end
                return false
            end)

            cheer = cheer + 1
        elseif cheer == 4 then
            -- Heal 10HP.
            local recov = bn_assets.Recovery.new(player, 10)
            Field.spawn(recov, player:current_tile())

            -- Every player on your team heals 5HP. Not yourself
            Field.find_players(function(playr)
                if player:team() ~= Team.Other and playr:team() == player:team() and playr:id() ~= player:id() then
                    local recov2 = bn_assets.Recovery.new(playr, 5)
                    Field.spawn(recov2, playr:current_tile())
                end
                return false
            end)

            cheer = cheer + 1
        elseif cheer == 5 then
            cheer = cheer + 1

            if sumn == 0 then
                local virus = CardProperties.from_package("dev.GladeWoodsgrove.Summon.Spikey")
                virus.time_freeze = false
                player:queue_action(Action.from_card(player, virus))
                sumn = 2
                return Action.new(player, "SPECIAL")
            else
                -- Gain chip damage plus 10
                local cheer_boost = AuxProp.new()
                    :require_card_damage(Compare.GE, 1)
                    :increase_card_damage(10)
                    :once()
                player:add_aux_prop(cheer_boost)
            end
        elseif cheer == 10 then
            -- Makes your next CS a BigBomb.
            big = true

            -- Other players except yourself gain a PlusBomb on using their CS.
            Field.find_players(function(playr)
                if player:team() ~= Team.Other and playr:team() == player:team() and playr:id() ~= player:id() then
                    local pew_prop = AuxProp.new()
                        :require_action(ActionType.Charged)
                        :intercept_action(function(action)
                            spawn_bomb(player, true)
                            return action
                        end)
                        :once()
                    player:add_aux_prop(pew_prop)
                end
                return false
            end)

            cheer = cheer + 1
        else
            cheer = cheer + 1
        end
        return Action.new(player, "CHEER")
    end
end
