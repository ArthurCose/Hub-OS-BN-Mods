---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("battle.png")
local NAVI_ANIM_PATH = _folder_path .. "battle.animation"
local ELECMAN_AUDIO = Resources.load_audio("elecman_shock.ogg")
local THUNDER_TEXTURE = bn_assets.load_texture("bn3_lightning.png")
local THUNDER_ANIM_PATH = bn_assets.fetch_animation_path("bn3_lightning.animation")
local THUNDER_AUDIO = bn_assets.load_audio("elementman_thunder.ogg")
local HIT_TEXTURE = bn_assets.load_texture("bn6_hit_effects.png")
local HIT_ANIM_PATH = bn_assets.fetch_animation_path("bn6_hit_effects.animation")
local shadow = bn_assets.load_texture("navi_shadow.png")

---@param user Entity
---@param props CardProperties
function card_init(user, props)
    local action = Action.new(user)
    action:set_lockout(ActionLockout.new_sequence())
    action:create_step()

    local previously_visible
    local navi ---@type Entity
    local navi_animation ---@type Animation

    action.on_execute_func = function()
        previously_visible = user:sprite():visible()

        local spawn_tile = user:current_tile()

        navi = Artifact.new(user:team())
        navi:set_shadow(shadow)
        navi:set_facing(user:facing())
        navi:sprite():set_texture(NAVI_TEXTURE)
        navi_animation = navi:animation()
        navi_animation:load(NAVI_ANIM_PATH)
        navi:hide()

        ChipNaviLib.swap_in(navi, user, function()
            -- one pass of idle
            navi_animation:set_state("CHARACTER_IDLE")
            navi_animation:on_complete(function()
                -- thunderbolt startup
                navi_animation:set_state("V_THUNDERBOLT_START")
                Resources.play_audio(ELECMAN_AUDIO, AudioBehavior.Default)
                navi_animation:on_complete(function()
                    -- thunderbolt loop: search and zap enemies every 5 frames
                    navi_animation:set_state("V_THUNDERBOLT_LOOP")
                    navi_animation:set_playback(Playback.Loop)

                    local function finish_loop()
                        ChipNaviLib.swap_in(user, navi, function()
                            action:end_action()
                        end)
                    end

                    local elapsed = 0
                    local DURATION = 180 -- 3 seconds at 60fps

                    -- master tick: counts total elapsed frames across all phases
                    local tick_comp = navi:create_component(Lifetime.Scene)
                    tick_comp.on_update_func = function() elapsed = elapsed + 1 end

                    local function spawn_lightning(target_tile)
                        local spell = Spell.new(user:team())
                        spell:set_texture(THUNDER_TEXTURE)
                        local spell_anim = spell:animation()
                        spell_anim:load(THUNDER_ANIM_PATH)
                        spell_anim:set_state("DEFAULT")
                        spell_anim:on_complete(function() spell:erase() end)
                        spell:set_hit_props(HitProps.from_card(
                            props,
                            user:context()
                        ))
                        spell.on_collision_func = function(self, other)
                            local fx = Artifact.new()
                            fx:set_texture(HIT_TEXTURE)
                            local fx_anim = fx:animation()
                            fx_anim:load(HIT_ANIM_PATH)
                            fx_anim:set_state("ELEC")
                            fx_anim:on_complete(function() fx:erase() end)
                            Field.spawn(fx, self:current_tile())
                        end
                        spell.on_update_func = function(self) self:attack_tile() end
                        Field.spawn(spell, target_tile)
                    end

                    local function spawn_obstacle_lightning(target_tile)
                        local spell = Spell.new(user:team())
                        spell:set_texture(THUNDER_TEXTURE)
                        local spell_anim = spell:animation()
                        spell_anim:load(THUNDER_ANIM_PATH)
                        spell_anim:set_state("DEFAULT")
                        spell_anim:on_complete(function() spell:erase() end)
                        spell:set_hit_props(HitProps.from_card(
                            props,
                            user:context()
                        ))
                        spell.on_collision_func = function(self, other)
                            -- hit any enemies in the 3x3 area around the obstacle
                            local cx = self:current_tile():x()
                            local cy = self:current_tile():y()
                            local splash_props = HitProps.from_card(
                                props,
                                user:context()
                            )
                            splash_props.flags = splash_props.flags | Hit.Paralyze

                            for dx = -1, 1 do
                                for dy = -1, 1 do
                                    local splash_tile = Field.tile_at(cx + dx, cy + dy)
                                    if splash_tile then
                                        local splash = Spell.new(user:team())
                                        splash_props.status_durations[Hit.Paralyze] = 150
                                        splash:set_hit_props(splash_props)
                                        splash.on_collision_func = function(s, o)
                                            local fx = Artifact.new()
                                            fx:set_texture(HIT_TEXTURE)
                                            local fx_anim = fx:animation()
                                            fx_anim:load(HIT_ANIM_PATH)
                                            fx_anim:set_state("ELEC")
                                            fx_anim:on_complete(function() fx:erase() end)
                                            Field.spawn(fx, s:current_tile())
                                        end
                                        splash.on_update_func = function(s)
                                            s:attack_tile()
                                            s:erase()
                                        end
                                        Field.spawn(splash, splash_tile)
                                    end
                                end
                            end
                        end
                        spell.on_update_func = function(self) self:attack_tile() end
                        Field.spawn(spell, target_tile)
                    end

                    local function delay(frames, on_done)
                        local tick = 0
                        local comp = navi:create_component(Lifetime.Scene)
                        comp.on_update_func = function()
                            tick = tick + 1
                            if tick < frames then return end
                            comp:eject()
                            on_done()
                        end
                    end

                    local function flash_and_strike(tiles, frames, on_done, spawn_fn)
                        spawn_fn = spawn_fn or spawn_lightning
                        local tick = 0
                        local comp = navi:create_component(Lifetime.Scene)
                        comp.on_update_func = function()
                            tick = tick + 1
                            for _, t in ipairs(tiles) do
                                t:set_highlight(Highlight.Flash)
                            end
                            if tick < frames then return end
                            comp:eject()
                            Resources.play_audio(THUNDER_AUDIO, AudioBehavior.Default)
                            for _, t in ipairs(tiles) do spawn_fn(t) end
                            on_done()
                        end
                    end

                    local function do_cycle()
                        if elapsed >= DURATION then
                            tick_comp:eject()
                            finish_loop()
                            return
                        end

                        -- search within 5x5 around navi
                        local user_tile = navi:current_tile()
                        local ux, uy = user_tile:x(), user_tile:y()
                        local function in_range(e)
                            local t = e:current_tile()
                            return t and math.abs(t:x() - ux) <= 2 and math.abs(t:y() - uy) <= 2
                        end

                        local enemy_list = Field.find_characters(function(ch)
                            return not user:is_team(ch) and in_range(ch)
                        end)
                        local obstacle_list = Field.find_obstacles(function(ob)
                            return ob:owner() ~= nil and not user:is_team(ob) and in_range(ob)
                        end)

                        -- no enemies seen: shorten remaining loop to 40f
                        if #enemy_list == 0 then
                            DURATION = math.min(DURATION, elapsed + 90)
                        end

                        local target_tiles = {}
                        local obstacle_tiles = {}
                        for i = 1, #enemy_list do
                            local t = enemy_list[i]:current_tile()
                            if t then target_tiles[#target_tiles + 1] = t end
                        end
                        for i = 1, #obstacle_list do
                            local t = obstacle_list[i]:current_tile()
                            if t then obstacle_tiles[#obstacle_tiles + 1] = t end
                        end

                        if #target_tiles > 0 and #obstacle_tiles > 0 then
                            flash_and_strike(target_tiles, 20, function()
                                delay(40, function()
                                    flash_and_strike(obstacle_tiles, 20, function()
                                        delay(40, finish_loop)
                                    end, spawn_obstacle_lightning)
                                end)
                            end)
                        elseif #target_tiles > 0 then
                            flash_and_strike(target_tiles, 20, function()
                                delay(40, finish_loop)
                            end)
                        elseif #obstacle_tiles > 0 then
                            delay(40, function()
                                flash_and_strike(obstacle_tiles, 20, function()
                                    delay(40, finish_loop)
                                end, spawn_obstacle_lightning)
                            end)
                        else
                            -- nothing in range; wait 10f and try again
                            local wait = 0
                            local wait_comp = navi:create_component(Lifetime.Scene)
                            wait_comp.on_update_func = function()
                                wait = wait + 1
                                if wait < 10 then return end
                                wait_comp:eject()
                                do_cycle()
                            end
                        end
                    end

                    do_cycle()
                end)
            end)
        end)

        Field.spawn(navi, spawn_tile)
    end

    action.on_action_end_func = function()
        if previously_visible ~= nil then
            user:sprite():set_visible(previously_visible)
        end

        if navi and not navi:deleted() then
            navi:erase()
        end
    end

    return action
end
