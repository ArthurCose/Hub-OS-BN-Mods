local bn_assets = require("BattleNetwork.Assets")

---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")

local ICON_TEXTURE = Resources.load_texture("burn_stacks.png")
local ICON_ANIM = "burn_stacks.animation"

local CS_SFX = bn_assets.load_audio("flamethrower.ogg")
local OBJ_SFX = bn_assets.load_audio("fireburn.ogg")
local DASH_SFX = bn_assets.load_audio("aqua_stream.ogg")

---@param player Entity
function player_init(player)
    player:set_height(38.0)

    local base_texture = Resources.load_texture("battle.png")
    local base_animation_path = "battle.animation"
    local base_emotions_texture = player:emotions_texture()
    local base_charge_color = Color.new(225, 85, 85, 255)

    player:load_animation(base_animation_path)
    player:set_texture(base_texture)
    player:set_fully_charged_color(base_charge_color)
    player:set_charge_position(0, -20)
    player:set_height(55.0)

    EmotionsLib.implement_supported_full(player)

    local supp_burner = 0

    -- Passives
    local burn_aux_prop = AuxProp.new()
        :require_card_element(Element.Fire)
        :require_card_hit_flags_absent(Hit.BurnLDR)
        :intercept_card(function(card)
            card.hit_flags = card.hit_flags & ~Hit.mutual_exclusions_for(Hit.BurnLDR) | Hit.BurnLDR
            return card
        end)
    player:add_aux_prop(burn_aux_prop)

    local supp_burner_prop = AuxProp.new()
        :require_action(ActionType.Card)
        :require_context_start()
        :require_card_element(Element.Fire)
        :intercept_action(function(action)
            supp_burner = math.min(2, supp_burner + 1)
            return action
        end)
    player:add_aux_prop(supp_burner_prop)

    -- Passive icon
    local supp_icon
    local supp_anim
    local old_value
    local overlay_update = player:create_component(Lifetime.Scene)
    local emo = player:emotion_node()
    local time = 0
    overlay_update.on_update_func = function()
        if not supp_icon then
            supp_icon = emo:create_node()
            supp_icon:set_texture(ICON_TEXTURE)
            supp_icon:set_layer(-1)
            supp_icon:set_visible(true)
            supp_icon:set_offset(47, 0)

            if supp_icon.use_parent_shader then supp_icon:use_parent_shader(true) end
            if supp_icon.use_root_shader then supp_icon:use_root_shader(true) end

            supp_anim = Animation.new(ICON_ANIM)
            supp_anim:set_playback(Playback.Loop)
            supp_anim:set_state("0")
            supp_anim:apply(supp_icon)
        end
        if old_value ~= supp_burner then
            supp_anim:set_state(tostring(supp_burner))
            supp_anim:set_playback(Playback.Loop)
        end
        old_value = supp_burner
        supp_anim:sync_time(time)
        supp_anim:apply(supp_icon)
        if time >= 10 then time = 0 end
        time = time + 1
    end

    -- Attacks
    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end

    local function heat_chaser(player, spawn_tile, dir)
        if not spawn_tile or spawn_tile:is_edge() then return end

        local shot = Obstacle.new(player:team())
        shot:set_texture(base_texture)
        shot:set_facing(player:facing())
        shot:enable_sharing_tile(false)
        shot:enable_hitbox(true)
        shot:ignore_hole_tiles(false)
        shot:ignore_negative_tile_effects(true)
        shot:set_element(Element.Fire)

        local shot_anim = shot:animation()
        shot_anim:load(base_animation_path)
        if dir == Direction.Down then
            shot_anim:set_state("TOP_BURNER_IDLE")
        else
            shot_anim:set_state("BOTTOM_BURNER_IDLE")
        end
        shot_anim:set_playback(Playback.Loop)
        local obj_props = HitProps.new(15 + player:attack_level() * 10, Hit.Flinch | Hit.Flash, Element.Fire,
            player:context())

        local burn_props = HitProps.new(15 + player:attack_level() * 10,
            Hit.Flinch | Hit.Flash | Hit.PierceInvis | Hit.RetainIntangible, Element.Fire, player:context())

        shot:set_health(30)
        shot:set_hit_props(burn_props)

        shot.on_spawn_func = function(self)
            local artifact = bn_assets.MobMove.new("MEDIUM_START")
            local offset = shot:movement_offset()
            artifact:set_offset(offset.x, offset.y)
            Field.spawn(artifact, self:current_tile())
        end

        local target_tile
        local duration = 1
        local nearest = Field.find_nearest_characters(player, function(e)
            if player:facing() == Direction.Right then
                if player:current_tile():x() > e:current_tile():x() then return false end
            else
                if player:current_tile():x() < e:current_tile():x() then return false end
            end
            if player:team() ~= Team.Other then
                if e:team() == player:team() then return false end
            else
                if e:id() == player:id() then return false end
            end
            return true
        end)

        if #nearest > 0 then
            target_tile = Field.tile_at(nearest[1]:current_tile():x(), spawn_tile:y())
            duration = math.max(nearest[1]:current_tile():x() - shot:current_tile():x(),
                shot:current_tile():x() - nearest[1]:current_tile():x())
            if duration < 0 then duration = 1 end
        end

        if target_tile == nil then
            target_tile = spawn_tile:get_tile(shot:facing(), 2)
            duration = 2
        end

        local timer = 0
        local start_move = false
        local can_attack = false
        local dest
        local slide_t = 24 // duration
        shot.on_update_func = function(self)
            if not start_move then
                if not self:is_sliding() then
                    dest = self:get_tile(self:facing(), 1)
                    if self:current_tile() == target_tile or not dest:is_walkable() or dest:is_reserved() then
                        start_move = true
                        return
                    end
                    self:slide(dest, slide_t)
                end
            elseif self:is_sliding() == false then
                if timer == 0 then
                    if dir == Direction.Down then
                        shot_anim:set_state("TOP_BURNER_STARTUP")
                    else
                        shot_anim:set_state("BOTTOM_BURNER_STARTUP")
                    end
                    shot_anim:set_playback(Playback.Loop)
                elseif timer == 20 then
                    if dir == Direction.Down then
                        shot_anim:set_state("TOP_BURNER_ATTACK")
                    else
                        shot_anim:set_state("BOTTOM_BURNER_ATTACK")
                    end
                    shot_anim:set_playback(Playback.Loop)
                    Resources.play_audio(OBJ_SFX)
                    can_attack = true
                elseif timer == 50 then
                    if dir == Direction.Down then
                        shot_anim:set_state("TOP_BURNER_IDLE")
                    else
                        shot_anim:set_state("BOTTOM_BURNER_IDLE")
                    end
                    shot_anim:set_playback(Playback.Loop)
                    can_attack = false
                elseif timer >= 65 then
                    self:delete()
                end
                timer = timer + 1
                if can_attack then
                    shot:set_hit_props(burn_props)
                    self:attack_tile(self:get_tile(dir, 1))
                    self:attack_tile(self:get_tile(dir, 2))
                    self:get_tile(dir, 1):set_highlight(Highlight.Solid)
                    self:get_tile(dir, 2):set_highlight(Highlight.Solid)
                end
            end
            self:current_tile():find_entities(function(char)
                if Spell.from(char) then return false end
                if char then
                    shot:set_hit_props(obj_props)
                    self:attack_tile()
                end
                return false
            end)
        end

        shot.on_collision_func = function(self, other)
            if other:current_tile() == self:current_tile() then
                self:delete()
            end
        end

        shot.can_move_to_func = function()
            return true
        end

        shot.on_delete_func = function(self)
            local explosion = Explosion.new()
            explosion:set_offset(0, 0)
            Field.spawn(explosion, self:current_tile())
            self:erase()
        end

        Field.spawn(shot, spawn_tile)
    end

    local function spawn_flame(spawn_tile)
        if not spawn_tile then return end

        local flame = Spell.new(player:team())
        flame:set_facing(player:facing())
        local hit_props = HitProps.new(
            30 + math.min(5, player:attack_level()) * 20 + math.max(0, player:attack_level() - 5) * 10,
            Hit.Flinch | Hit.Flash,
            Element.Fire,
            player:context()
        )
        flame:set_hit_props(hit_props)
        flame:set_texture(base_texture)
        flame:set_offset(-4, 0)
        flame:set_tile_highlight(Highlight.Solid)

        local flame_anim = flame:animation()
        flame_anim:load(base_animation_path)
        flame_anim:set_state("ARM_FLAME")
        flame_anim:set_playback(Playback.Loop)
        local loops = 0
        flame_anim:on_complete(function()
            Resources.play_audio(CS_SFX)
            loops = loops + 1
            if loops >= 5 then flame:delete() end
        end)
        Resources.play_audio(CS_SFX)

        flame.on_update_func = function(self)
            flame:attack_tile()
            flame:attack_tile(flame:get_tile(flame:facing(), 1))
            flame:get_tile(flame:facing(), 1):set_highlight(Highlight.Solid)
            if flame:get_tile(flame:facing(), 2) then
                flame:attack_tile(flame:get_tile(flame:facing(), 2))
                flame:get_tile(flame:facing(), 2):set_highlight(Highlight.Solid)
            end
        end

        Field.spawn(flame, spawn_tile)
    end

    local function strike_burner(active)
        local action = Action.new(player, "BURNER_ARM_LOOP")
        action:override_animation_frames({ { 1, 5 }, { 1, 5 }, { 1, 2 },
            { 1, 4 }, { 2, 4 }, { 3, 4 },
            { 1, 4 }, { 2, 4 }, { 3, 4 },
            { 1, 4 }, { 2, 4 }, { 3, 4 },
            { 1, 4 }, { 2, 4 }, { 3, 4 },
        })

        action.on_execute_func = function(self)
            player:set_counterable(true)

            self:on_anim_frame(1, function()
                if active >= 1 and not player:get_tile(Direction.Up, 1):is_edge() then
                    local tile2 = player:get_tile(Direction.Up, 2)
                    local tile1 = player:get_tile(Direction.Up, 1)
                    if tile2 ~= nil and not tile2:is_edge() then
                        heat_chaser(player, tile2, Direction.Down)
                    else
                        heat_chaser(player, tile1, Direction.Down)
                    end
                    active = math.max(0, active - 1)
                    supp_burner = supp_burner - 1
                end
            end)

            self:on_anim_frame(2, function()
                if active >= 1 and not player:get_tile(Direction.Down, 1):is_edge() then
                    local tile2 = player:get_tile(Direction.Down, 2)
                    local tile1 = player:get_tile(Direction.Down, 1)
                    if tile2 ~= nil and not tile2:is_edge() then
                        heat_chaser(player, tile2, Direction.Up)
                    else
                        heat_chaser(player, tile1, Direction.Up)
                    end
                    supp_burner = supp_burner - 1
                    active = math.max(0, active - 1)
                end
            end)

            self:on_anim_frame(3, function()
                player:set_counterable(false)
            end)

            self:on_anim_frame(4, function()
                spawn_flame(player:get_tile(player:facing(), 1))
            end)
        end

        action.on_action_end_func = function()
            player:set_counterable(false)
        end
        return action
    end

    -- Charge time 95f - 75f
    player.calculate_charge_time_func = function() return 100 - player:charge_level() * 5 end

    -- Charge Shot
    player.charged_attack_func = function()
        return player:queue_action(strike_burner(supp_burner))
    end

    local function burn_jet(player)
        local action = Action.new(player, "BURN_DASH_LOOP")
        action:set_lockout(ActionLockout.new_sequence())

        ---@type Tile
        local original_tile
        ---@type Entity
        local attack_spell
        local hit_props = HitProps.new(90 + 10 * player:attack_level(),
            Hit.Flinch | Hit.Flash | Hit.BurnLDR | Hit.PierceGuard,
            Element.Fire, player:context())

        local on_attack_func = function(_, other)
            local offset = other:movement_offset()
            local hit_particle = bn_assets.HitParticle.new("FIRE")

            hit_particle:set_offset(
                offset.x + math.random(-16, 16),
                offset.y + math.random(-32, 0)
            )

            Field.spawn(hit_particle, other:current_tile())
        end

        action.on_execute_func = function()
            original_tile = player:current_tile()
            original_tile:reserve_for(player)

            attack_spell = Spell.new(player:team())
            attack_spell:set_hit_props(hit_props)
            attack_spell.on_attack_func = on_attack_func
            attack_spell:set_tile_highlight(Highlight.Solid)

            Field.spawn(attack_spell, original_tile)

            local animation = player:animation()
            animation:set_playback(Playback.Loop)

            Resources.play_audio(CS_SFX)
            Resources.play_audio(DASH_SFX)
        end

        local attack_step = action:create_step()
        local fall_step = action:create_step()

        ---@param tile Tile
        local can_move_to = function(tile)
            return (tile:is_walkable() or player:ignoring_hole_tiles()) and not tile:is_edge()
        end

        action.can_move_to_func = function(tile)
            return player:get_tile(player:facing(), 1) == tile
        end

        attack_step.on_update_func = function()
            -- copy player position and attack the current tile
            local current_tile = player:current_tile()

            current_tile:add_entity(attack_spell)
            local player_offset = player:movement_offset()
            attack_spell:set_movement_offset(player_offset.x, player_offset.y)
            attack_spell:attack_tile()
            if player:get_tile(player:facing(), 1) ~= nil then
                attack_spell:attack_tile(player:get_tile(player:facing(), 1))
                player:get_tile(player:facing(), 1):set_highlight(Highlight.Solid)
            end

            if not player:ignoring_hole_tiles() and not current_tile:is_walkable() and not current_tile:is_edge() then
                attack_step:complete_step()
                return
            end

            if not player:is_moving() then
                -- player movement
                local next_tile = player:get_tile(player:facing(), 1)

                if not next_tile or not can_move_to(player:current_tile()) then
                    attack_step:complete_step()
                    fall_step:complete_step()
                    return
                end

                player:slide(next_tile, 4)
            end
        end

        fall_step.on_update_func = function()
            fall_step.on_update_func = nil

            local movement_offset = player:movement_offset()
            local tile = player:current_tile()

            player:cancel_movement()

            tile:add_entity(player)
            player:set_movement_offset(0, 0)
            player:set_offset(movement_offset.x, movement_offset.y)

            local animation = player:animation()

            animation:set_state("CHARACTER_MOVE", { { 1, 1 }, { 2, 2 }, { 4, 2 } })
            animation:on_complete(function()
                player:set_offset(0, 0)
                fall_step:complete_step()
            end)
        end

        local return_step = action:create_step()
        return_step.on_update_func = function()
            original_tile:add_entity(player)

            local animation = player:animation()
            animation:set_state("CHARACTER_IDLE",
                { { 1, 3 }, { 2, 3 }, { 1, 3 }, { 2, 3 }, { 1, 3 }, { 2, 3 }, { 1, 3 } })
            animation:on_complete(function()
                return_step:complete_step()
            end)

            return_step.on_update_func = nil
        end

        action.on_action_end_func = function(self)
            if original_tile then
                original_tile:add_entity(player)
                original_tile:remove_reservation_for(player)
            end

            if attack_spell then
                attack_spell:delete()
            end

            player:set_offset(0, 0)
        end

        return action
    end

    -- Charging passive & BurnJet Special
    local build_up = 0
    local component = player:create_component(Lifetime.ActiveBattle)
    component.on_update_func = function()
        if player:charge_progress() == 1 then
            if build_up >= 120 then
                supp_burner = math.min(2, supp_burner + 1)
                build_up = 0
            end
            build_up = build_up + 1
        end
        -- BurnJet Special
        if supp_burner >= 2 and player:input_has(Input.Pressed.Special) and not player:is_inactionable() then
            player:cancel_actions()
            supp_burner = 0
            local action = Action.new(player, "BURN_DASH_START")
            action:override_animation_frames({ { 1, 3 }, { 2, 3 }, { 1, 3 }, { 2, 3 }, { 1, 3 }, { 2, 3 }, { 1, 3 }, { 2, 3 }, { 1, 3 } })

            action.on_execute_func = function(self)
                player:set_counterable(true)
                local tile2 = player:get_tile(Direction.Up, 2)
                local tile1 = player:get_tile(Direction.Up, 1)
                local tile4 = player:get_tile(Direction.Down, 2)
                local tile3 = player:get_tile(Direction.Down, 1)
                if tile2 ~= nil and not tile2:is_edge() then
                    heat_chaser(player, tile2, Direction.Down)
                else
                    heat_chaser(player, tile1, Direction.Down)
                end

                if tile4 ~= nil and not tile4:is_edge() then
                    heat_chaser(player, tile4, Direction.Up)
                else
                    heat_chaser(player, tile3, Direction.Up)
                end
                player:queue_action(burn_jet(player))
            end

            action.on_action_end_func = function(self)
                player:set_counterable(false)
            end
            return player:queue_action(action)
        end
    end

    player.calculate_card_charge_time_func = function(self, c_prop)
        if (c_prop.element == Element.Fire or c_prop.secondary_element == Element.Fire) and not c_prop.time_freeze then
            return 60
        elseif (c_prop.element == Element.Fire or c_prop.secondary_element == Element.Fire) and (c_prop.card_class == CardClass.Mega or c_prop.card_class == CardClass.Giga) and not c_prop.time_freeze then
            return 60
        end
    end

    -- Chip charge burners
    player.charged_card_func = function(self, card_properties)
        local tile2 = player:get_tile(Direction.Up, 2)
        local tile1 = player:get_tile(Direction.Up, 1)
        local tile4 = player:get_tile(Direction.Down, 2)
        local tile3 = player:get_tile(Direction.Down, 1)
        if card_properties.card_class == CardClass.Mega or card_properties.card_class == CardClass.Giga then
            if tile2 ~= nil and not tile2:is_edge() then
                heat_chaser(player, tile2, Direction.Down)
            else
                heat_chaser(player, tile1, Direction.Down)
            end

            if tile4 ~= nil and not tile4:is_edge() then
                heat_chaser(player, tile4, Direction.Up)
            else
                heat_chaser(player, tile3, Direction.Up)
            end
        else
            if player:get_tile(Direction.Down, 1):is_edge() then
                heat_chaser(player, tile2, Direction.Down)
            elseif player:get_tile(Direction.Up, 1):is_edge() then
                heat_chaser(player, tile4, Direction.Up)
            else
                local rng = math.random(1, 2)
                if rng == 1 then
                    if tile2 ~= nil and not tile2:is_edge() then
                        heat_chaser(player, tile2, Direction.Down)
                    else
                        heat_chaser(player, tile1, Direction.Down)
                    end
                else
                    if tile4 ~= nil and not tile4:is_edge() then
                        heat_chaser(player, tile4, Direction.Up)
                    else
                        heat_chaser(player, tile3, Direction.Up)
                    end
                end
            end
        end
        return Action.from_card(player, card_properties)
    end
end
