---@param status Status
function status_init(status)
    local owner = status:owner()

    local cleanup
    owner:sprite():set_shader_effect(SpriteShaderEffect.Grayscale)

    ---@type DefenseRule?
    local stone_defense_rule = DefenseRule.new(DefensePriority.Body, DefenseOrder.CollisionOnly)

    local no_flash_aux_prop = AuxProp.new()
        :declare_immunity(Hit.Flash | Hit.Flinch)

    owner:add_aux_prop(no_flash_aux_prop)

    local stone_bod_aux_prop = AuxProp.new()
        :require_hit_flags_absent(Hit.PierceGuard | Hit.Drain)
        :decrease_hit_damage("DAMAGE - 1")

    owner:add_aux_prop(stone_bod_aux_prop)

    local weakness_prop = AuxProp.new()
        :require_hit_flags(Hit.PierceGuard)
        :increase_hit_damage("DAMAGE")
        :with_callback(function()
            local alert_artifact = Alert.new()
            alert_artifact:sprite():set_never_flip(true)

            local movement_offset = owner:movement_offset()
            alert_artifact:set_offset(movement_offset.x, movement_offset.y - owner:height())

            Field.spawn(alert_artifact, owner:current_tile())

            cleanup()
            status:set_remaining_time(0)
        end)

    owner:add_aux_prop(weakness_prop)

    stone_defense_rule.on_replace_func = function()
        cleanup()
        status:set_remaining_time(0)
    end

    owner:add_defense_rule(stone_defense_rule --[[@as DefenseRule]])

    cleanup = function()
        if stone_defense_rule then
            owner:remove_aux_prop(no_flash_aux_prop)
            owner:remove_defense_rule(stone_defense_rule)
            owner:remove_aux_prop(stone_bod_aux_prop)
            owner:remove_aux_prop(weakness_prop)
            stone_defense_rule = nil
        end
    end

    status.on_delete_func = function()
        owner:sprite():set_shader_effect(SpriteShaderEffect.None)
        cleanup()
    end
end
