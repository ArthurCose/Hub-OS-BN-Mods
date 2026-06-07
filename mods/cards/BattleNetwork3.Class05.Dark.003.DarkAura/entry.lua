local bn_assets = require("BattleNetwork.Assets")

local BARRIER_TEXTURE = Resources.load_texture("bn6_lifeaura.png")
local BARRIER_ANIMATION_PATH = bn_assets.fetch_animation_path("bn6_lifeaura.animation")
local BARRIER_UP_SOUND = bn_assets.load_audio("lifeaura.ogg")

local BarrierLib = require("dev.GladeWoodsgrove.library.BarriersAndAuras")

function card_init(user, props)
    local action = Action.new(user)
    local step = action:create_step()
    action:set_lockout(ActionLockout.new_sequence())

    -- Inputs are (owner, health)
    local aura = BarrierLib.new_aura(user, 300)

    -- Aura visuals
    aura:set_texture(BARRIER_TEXTURE)
    aura:set_animation_path(BARRIER_ANIMATION_PATH)
    aura:set_active_state("BARRIER_IDLE")
    aura:set_removal_timer(1500)
    aura:set_fade_state("BARRIER_FADE")
    aura:set_display_health(true)

    -- Weakness
    aura:set_weakness_element({ Element.Wind })

    local timer = 0
    step.on_update_func = function(self)
        timer = timer + 1
        if timer < 60 then return end
        self:complete_step()
    end

    action.on_execute_func = function(self)
        -- Apply aura
        aura:add_to_owner()

        -- Sound
        Resources.play_audio(BARRIER_UP_SOUND)

        --------------------------------------------------
        -- 🦠 DARK CHIP BUGS 
        --------------------------------------------------
        user:boost_augment("BattleNetwork6.Bugs.BattleHPBug", 1)
        user:boost_augment("BattleNetwork6.Bugs.Custom-", 1)
        user:boost_augment("BattleNetwork.Bugs.CustomDamageBug", 1)
    end

    return action
end
