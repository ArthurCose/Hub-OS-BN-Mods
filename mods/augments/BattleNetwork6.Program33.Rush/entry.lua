---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
local bn_assets = require("BattleNetwork.Assets")
local copy_visuals = require("./copy_visuals")

local TEXTURE = bn_assets.load_texture("bn6_rush.png")
local ANIM_PATH = bn_assets.fetch_animation_path("bn6_rush.animation")

local SHADOW_TEXTURE = bn_assets.load_texture("bomb_shadow.png")

local APPEAR_AUDIO = bn_assets.load_audio("blackwing_appear.ogg")
local BITE_AUDIO = bn_assets.load_audio("rush_bite.ogg")

---@param owner Entity
---@param target Entity
local function start_rush_action(owner, target)
    local rush = Artifact.new(owner:team())
    rush:set_facing(owner:facing())

    local action = Action.new(rush)
    action:set_lockout(ActionLockout.new_sequence())

    local rush_card_props = CardProperties.new()
    rush_card_props.time_freeze = true
    rush_card_props.short_name = "Rush"
    rush_card_props.prevent_time_freeze_counter = true
    action:set_card_properties(rush_card_props)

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

        if previously_visible then
            owner_clone.on_spawn_func = function()
                owner:hide()
            end

            Field.spawn(owner_clone, owner:current_tile())
            ChipNaviLib.create_exit_step(action, owner_clone)
        end

        ChipNaviLib.create_delay_step(action, 30)

        local rush_step = action:create_step()
        rush_step.on_update_func = function()
            rush_step.on_update_func = nil

            if not owner:deleted() then
                rush:set_facing(owner:facing())
            end

            Resources.play_audio(APPEAR_AUDIO)

            rush:set_texture(TEXTURE)
            rush:set_shadow(SHADOW_TEXTURE)

            local rush_anim = rush:animation()
            rush_anim:load(ANIM_PATH)
            rush_anim:set_state("SPAWN")
            rush_anim:on_complete(function()
                rush_anim:set_state("SNIFF")
                rush_anim:on_complete(function()
                    if target:deleted() then
                        rush_step:complete_step()
                        return
                    end

                    rush:teleport(target:current_tile())

                    rush_anim:set_state("JUMP")
                    rush_anim:on_complete(function()
                        local bite_loops = 7

                        rush_anim:set_state("BITE")
                        rush_anim:set_playback(Playback.Loop)
                        rush_anim:on_complete(function()
                            if bite_loops == 0 then
                                rush_step:complete_step()
                                return
                            end

                            Resources.play_audio(BITE_AUDIO)
                            bite_loops = bite_loops - 1
                        end)
                    end)
                end)
            end)
        end

        local attack_step = action:create_step()
        attack_step.on_update_func = function()
            attack_step:complete_step()

            if target:deleted() then
                return
            end

            local props = HitProps.new(
                0,
                Hit.Paralyze | Hit.PierceInvis,
                Element.None,
                owner:context(),
                Drag.None
            )

            props.status_durations[Hit.Paralyze] = 150

            local hitbox = Hitbox.new(owner:team())
            hitbox:set_hit_props(props)
            Field.spawn(hitbox, target:current_tile())
        end

        if previously_visible then
            ChipNaviLib.create_enter_step(action, owner_clone)
        end
    end

    action.on_action_end_func = function()
        rush:erase()
    end

    Field.spawn(rush, owner:current_tile())
    rush:queue_action(action)
end

---@param entity Entity
---@param aug_owner Entity
---@param cleanup fun()
local function track(entity, aug_owner, cleanup)
    local rush_prop = AuxProp.new()
        :require_action(ActionType.Card)
        :require_card_tag("APPLY_RUSH")
        :intercept_action(function(action)
            if TurnGauge.frozen() == true then return action end

            cleanup()

            start_rush_action(aug_owner, action:owner())

            return nil
        end)

    entity:add_aux_prop(rush_prop)

    return rush_prop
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
        if owner:get_augment("BattleNetwork6.Bugs.RushDisabled") ~= nil then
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
