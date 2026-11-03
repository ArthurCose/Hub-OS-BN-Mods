local bn_assets = require("BattleNetwork.Assets")

local bn_helpers = require("BattleNetwork.Assets")

local HEAL_TEXTURE = bn_helpers.load_texture("recover.png")
local HEAL_ANIMATION = bn_helpers.fetch_animation_path("recover.animation")
local Heal_AUDIO = bn_helpers.load_audio("recover.ogg")

local BarrierLib = require("dev.GladeWoodsgrove.library.BarriersAndAuras")
local BARRIER_TEXTURE = Resources.load_texture("leaf_shield.png")
local BARRIER_ANIMATION_PATH = _folder_path .. ("leaf_shield.animation")
local BARRIER_UP_SOUND = bn_assets.load_audio("bblwrap_pop.ogg")
local DESTRUCTION_SOUND = bn_assets.load_audio("bubble_pop.ogg")



function card_init(user, props)
    local entity = user:owner()
    local enemy_list = nil
    local action = Action.new(user)
    local step = action:create_step()
    action:set_lockout(ActionLockout.new_sequence())

    -- Inputs are (owner, health)
    local barrier = BarrierLib.new_barrier(user, 1)
    local barrier_hp = barrier
    -- Barrier/Aura data
    -- Texture & Animiation Path
    barrier:set_texture(BARRIER_TEXTURE)
    barrier:set_animation_path(BARRIER_ANIMATION_PATH)

    -- Animation State that loops while active
    barrier:set_active_state("LEAFSHIELD")

    -- Animation State that plays once when disappearing.
    barrier:set_destroyed_state("BARRIER_Fade")

    -- Sound to play when barrier health drops to zero.
    barrier:set_destruction_sound(DESTRUCTION_SOUND)

    -- Mechnical data
    -- Set element that destroys the defense on hit.
    barrier:set_weakness_element({ Element.Fire, Element.Wind })

    local timer = 0
    step.on_update_func = function(self)
        timer = timer + 1
        if timer < 60 then return end
        self:complete_step()
    end

    local offset = { x = 0, y = -math.ceil(user:height() / 2) }

   

        local fire_weakness = AuxProp.new()
            :require_hit_flags_absent(Hit.Drain)
            :require_hit_element(Element.Fire)
            :increase_hit_damage("DAMAGE")
            :with_callback(function()
                -- BubbleWrap shouldn't block damage on a wekaness hit (Fire)
                barrier:set_blocks_damage_on_weakness_hit(false)

                local alert_artifact = Alert.new()
                alert_artifact:sprite():set_never_flip(true)

                local movement_offset = user:movement_offset()
                alert_artifact:set_offset(movement_offset.x, movement_offset.y - user:height())

                Field.spawn(alert_artifact, user:current_tile())
                barrier:remove_barrier()
            end)
            :once()

        user:add_aux_prop(fire_weakness)

        
        -- Play the audio
        Resources.play_audio(BARRIER_UP_SOUND)
    
     action.on_execute_func = function(self)
        -- Adds the barrier to the user, completing the process.
        barrier:add_to_owner(offset)

        barrier:set_on_hit_func(function(block_damage, entity, user, hit_props)
            if hit_props.damage == 0 then return end
            local enemy_filter = function(character) return character:team() ~= entity:team() and character:hittable() end
            enemy_list = Field.find_nearest_characters(entity, enemy_filter)
            local recovery_artifact = bn_assets.Recovery.new(user, hit_props.damage)
            Field.spawn(recovery_artifact, user:current_tile())
            user:remove_aux_prop(fire_weakness)
        end)

end
 return action
end
