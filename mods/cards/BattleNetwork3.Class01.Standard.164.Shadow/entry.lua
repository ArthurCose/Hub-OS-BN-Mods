---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
local START_SFX = bn_assets.load_audio("shadow_status.ogg")
local END_SFX = bn_assets.load_audio("appear.ogg")

---@param user Entity
function card_init(user)
    local action = Action.new(user)
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
        local sprite = user:sprite()
        local color = Color.new(0, 0, 0, 255)

        local shadow_rule = IntangibleRule.new()

        shadow_rule.duration = 240

        local original_color = user:sprite():color()
        local component = user:create_component(Lifetime.Scene)

        Resources.play_audio(START_SFX)

        -- Require Sword element to pierce.
        shadow_rule.element_weaknesses = { Element.Sword }

        shadow_rule.hit_weaknesses = Hit.Drain

        component.on_update_func = function()
            sprite:set_color(color)
            sprite:set_color_mode(ColorMode.Multiply)
        end

        shadow_rule.on_deactivate_func = function()
            -- Return the sprite to the original color.
            Resources.play_audio(END_SFX)

            sprite:set_color(original_color)
            component:eject()
        end

        -- Set intangible.
        user:set_intangible(true, shadow_rule)
    end

    return action
end
