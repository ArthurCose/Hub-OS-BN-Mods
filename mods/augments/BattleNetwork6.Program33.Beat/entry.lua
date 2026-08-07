---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
local bn_assets = require("BattleNetwork.Assets")
local copy_visuals = require("./copy_visuals")

local TEXTURE = bn_assets.load_texture("bn6_beat.png")
local ANIM_PATH = bn_assets.fetch_animation_path("bn6_beat.animation")

local SHADOW_TEXTURE = bn_assets.load_texture("bomb_shadow.png")

local DIVE_AUDIO = bn_assets.load_audio("beat_dive.ogg")
local GRAB_AUDIO = bn_assets.load_audio("beat_snatch.ogg")

---@param owner Entity
---@param target Entity
local function start_beat_action(owner, target)
    -- create beat
    local beat = Artifact.new(owner:team())
    Field.spawn(beat, target:current_tile())

    -- create action
    local action = Action.new(beat)
    action:set_lockout(ActionLockout.new_sequence())

    local beat_card_props = CardProperties.new()
    beat_card_props.time_freeze = true
    beat_card_props.short_name = "Beat"
    beat_card_props.prevent_time_freeze_counter = true
    action:set_card_properties(beat_card_props)

    -- beat target data
    local initial_elevation = 128
    local goal_elevation = target:height() + 12
    local initial_offset_x = -Tile:width() * Field.width()

    beat:set_elevation(initial_elevation)

    local owner_clone = Artifact.new()
    copy_visuals(owner_clone, owner)

    action.on_execute_func = function()
        local previously_visible = not owner:deleted() and owner:sprite():visible()

        action:on_end(function()
            owner_clone:delete()

            if not owner:deleted() then
                owner:sprite():set_visible(previously_visible)
            end
        end)

        local beat_anim = beat:animation()
        beat_anim:load(ANIM_PATH)

        -- building action steps
        if previously_visible then
            owner_clone.on_spawn_func = function()
                owner:hide()
            end

            Field.spawn(owner_clone, owner:current_tile())
            ChipNaviLib.create_exit_step(action, owner_clone)
        end

        ChipNaviLib.create_delay_step(action, 30)

        local spawn_step = action:create_step()
        local spawn_loops = 8
        spawn_step.on_update_func = function()
            if target:deleted() then
                action:end_action()
                return
            end

            Resources.play_audio(DIVE_AUDIO)

            -- finish building beat
            beat:set_texture(TEXTURE)
            beat:set_shadow(SHADOW_TEXTURE)

            -- set initial position
            target:current_tile():add_entity(beat)

            beat:set_facing(target:facing_away())

            if beat:facing() == Direction.Left then
                initial_offset_x = -initial_offset_x
            end

            beat:set_offset(initial_offset_x, 0)

            -- animate
            beat_anim:set_state("SPAWN")
            beat_anim:set_playback(Playback.Loop)
            beat_anim:on_complete(function()
                if spawn_loops == 0 then
                    beat_anim:set_state("DIVE")
                    beat_anim:set_playback(Playback.Once)
                else
                    spawn_loops = spawn_loops - 1
                end
            end)

            spawn_step:complete_step()
        end

        local dive_step = action:create_step()
        local dive_time = 0
        dive_step.on_update_func = function()
            dive_time = dive_time + 1
            local progress = dive_time / 32
            beat:set_offset(initial_offset_x * (1 - progress), 0)
            beat:set_elevation(
                initial_elevation +
                (goal_elevation - initial_elevation) * math.sin(progress * math.pi * 0.5)
            )

            if progress < 1 then
                return
            end

            dive_step:complete_step()

            Resources.play_audio(GRAB_AUDIO)

            beat_anim:set_state("HOVER")
            beat_anim:set_playback(Playback.Loop)
        end

        local hover_step = action:create_step()
        local hover_time = 0
        hover_step.on_update_func = function()
            hover_time = hover_time + 1

            if hover_time < 60 then
                return
            end

            hover_step.on_update_func = nil

            beat_anim:set_state("TAKEOFF")
            beat_anim:on_complete(function()
                beat_anim:set_state("ESCAPE")
                beat_anim:set_playback(Playback.Loop)
                hover_step:complete_step()
            end)
        end

        local escape_step = action:create_step()
        local escape_time = 0
        escape_step.on_update_func = function()
            escape_time = escape_time + 1
            local progress = escape_time / 32
            beat:set_offset(-initial_offset_x * progress, 0)
            beat:set_elevation(
                goal_elevation +
                (initial_elevation - goal_elevation) * math.sin(progress * math.pi * 0.5)
            )

            if progress < 1 then
                return
            end

            escape_step:complete_step()
        end

        if previously_visible then
            ChipNaviLib.create_enter_step(action, owner_clone)
        end
    end

    action.on_action_end_func = function()
        beat:delete()
    end

    beat:queue_action(action)
end

---@param entity Entity
---@param aug_owner Entity
---@param cleanup fun()
local function track(entity, aug_owner, cleanup)
    local beat_prop = AuxProp.new()
        :require_card_class_absent(CardClass.Standard)
        :require_card_class_absent(CardClass.Recipe)
        :require_card_class_absent(CardClass.Dark)
        :intercept_action(function(action)
            if TurnGauge.frozen() then return action end

            cleanup()

            start_beat_action(aug_owner, action:owner())

            return nil
        end)

    entity:add_aux_prop(beat_prop)

    return beat_prop
end

---@param augment Augment
function augment_init(augment)
    local owner = augment:owner()

    local aux_prop_list = {}

    local function cleanup()
        owner:remove_on_delete(cleanup)

        for key, value in pairs(aux_prop_list) do
            local remove_target = Field.get_entity(key)

            if remove_target then
                remove_target:remove_aux_prop(value)
            end
        end
    end

    owner:on_delete(cleanup)

    local search_component = owner:create_component(Lifetime.ActiveBattle)
    search_component.on_update_func = function(self)
        self:eject()

        -- If we've bugged this program, it won't activate, so do nothing.
        if owner:get_augment("BattleNetwork6.Bugs.BeatDisabled") ~= nil then
            cleanup()
            return
        end

        local enemy_team_list = Field.find_characters(function(entity)
            return not owner:is_team(entity:team()) and entity:id() ~= owner:id()
        end)

        for i = 1, #enemy_team_list, 1 do
            local enemy = enemy_team_list[i]
            aux_prop_list[enemy:id()] = track(enemy, owner, cleanup)
        end
    end
end
