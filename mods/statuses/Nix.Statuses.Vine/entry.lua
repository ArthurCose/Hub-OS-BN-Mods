local bn_assets = require("BattleNetwork.Assets")
local TEXTURE = Resources.load_texture("VineStatuses.png")
local SFX_HIT = bn_assets.load_audio("hit.ogg")
local animator = Animation.new()
animator:load("VineStatuses.animation")

--base duration = 120f
---@param status Status
function status_init(status)
    local entity = status:owner()
    local sprite = entity:create_node()
    sprite:set_texture(TEXTURE)
    sprite:set_offset(0, -entity:height() / 2)
    sprite:set_layer(-1)

    local animator = Animation.new()
    animator:load("VineStatuses.animation")
    
    local animator_state = "STATUS"

    animator:set_state(animator_state)
    animator:set_playback(Playback.Loop)
    animator:apply(sprite)

    local component = entity:create_component(Lifetime.ActiveBattle)
    local status_out_played = false
    local sound_counter = 0

    component.on_update_func = function()
        local remaining_time = status:remaining_time()
        
        -- 効果終了0.1秒前でSTATUS_OUT
        if remaining_time <= 6 and not status_out_played then
            animator:set_state("STATUS_OUT")
            animator:set_playback(Playback.Once)
            status_out_played = true
        end

        local movement_offset = entity:movement_offset()
        sprite:set_offset(movement_offset.x, movement_offset.y)
        animator:update()
        animator:apply(sprite)
    end
     
    -- 60Fごとに20ダメージ + flinch
    local vine_aux_prop = AuxProp.new()
        :require_interval(60)
        :require_health(Compare.GT, 1)
        :with_callback(function()
            
            local hit = HitProps.new(20, Hit.Drain | Hit.PierceGuard, Element.None)
            Resources.play_audio(SFX_HIT)
            entity:hit(hit)
            
        end)
    entity:add_aux_prop(vine_aux_prop)

    status.on_delete_func = function()
        entity:sprite():remove_node(sprite)
        component:eject()
        entity:remove_aux_prop(vine_aux_prop)
    end
end