local bn_helpers = require("BattleNetwork.Assets")

local gunhilt_texture = bn_helpers.load_texture("gun_del_sol_buster.png")
local gunhilt_anim_path = bn_helpers.fetch_animation_path("gun_del_sol_buster.animation")
local sunray_texture = bn_helpers.load_texture("gun_del_sol_ray.png")
local sunray_anim_path = bn_helpers.fetch_animation_path("gun_del_sol_ray.animation")
local sun_noise = bn_helpers.load_audio("gundel_3.ogg")

local function create_damage_spell(user, props)
    local spell_damage = Spell.new(user:team())

    local facing = user:facing()

    local second_row = false
    if props.short_name == "GunDelEX" then second_row = true end

    spell_damage:set_hit_props(
        HitProps.new(
            4,
            props.hit_flags,
            props.element,
            props.secondary_element,
            user:context(),
            Drag.None
        )
    )

    spell_damage.on_update_func = function(self)
        local own_tile = self:current_tile() --Dawn: get the tile this entity is on
        own_tile:set_highlight(Highlight.Flash)
        own_tile:attack_entities(self)

        local up_tile = own_tile:get_tile(Direction.Up, 1) --Dawn: get the tile above
        if up_tile and not up_tile:is_edge() then
            up_tile:set_highlight(Highlight.Flash)
            up_tile:attack_entities(self)
        end

        local down_tile = own_tile:get_tile(Direction.Down, 1) --Dawn: get the tile below
        if down_tile and not down_tile:is_edge() then
            down_tile:set_highlight(Highlight.Flash)
            down_tile:attack_entities(self)
        end

        if second_row then
            local forward_tile = own_tile:get_tile(facing, 1)
            if forward_tile and not forward_tile:is_edge() then
                forward_tile:set_highlight(Highlight.Flash)
                forward_tile:attack_entities(self)
            end

            local forward_up_tile = own_tile:get_tile(Direction.join(Direction.Up, facing), 1)
            if forward_up_tile and not forward_up_tile:is_edge() then
                forward_up_tile:set_highlight(Highlight.Flash)
                forward_up_tile:attack_entities(self)
            end

            local forward_down_tile = own_tile:get_tile(Direction.join(Direction.Down, facing), 1)
            if forward_down_tile and not forward_down_tile:is_edge() then
                forward_down_tile:set_highlight(Highlight.Flash)
                forward_down_tile:attack_entities(self)
            end
        end

        self:erase()
    end

    return spell_damage
end

local function summon_sun(user, props, frame_wait)
    local spell = Spell.new(user:team())
    spell:set_facing(user:facing())
    spell:set_texture(sunray_texture)
    spell:set_layer(-3)

    local anim = spell:animation()
    anim:load(sunray_anim_path)

    if props.short_name == "GunDelEX" then
        anim:set_state("OUTDOORS_EX")
    else
        anim:set_state("OUTDOORS")
    end

    anim:set_playback(Playback.Loop)

    local time = 0
    local frame_limit = frame_wait - 14
    local sun_noise_countdown = 0

    spell.on_update_func = function(self)
        if time > frame_limit then
            self:delete()
            return
        end

        if time > 0 then
            local tile = user:get_tile(user:facing(), 2)

            if tile then
                local damage_spell = create_damage_spell(self, props)
                Field.spawn(damage_spell, tile)
            end

            if sun_noise_countdown <= 0 then
                Resources.play_audio(sun_noise, AudioBehavior.Default)
                sun_noise_countdown = 15
            end

            sun_noise_countdown = sun_noise_countdown - 1
        end

        time = time + 1
    end

    return spell
end

function card_init(user, props)
    local frame_wait = 0
    if props.short_name == "GunDelS1" then
        frame_wait = 74
    elseif props.short_name == "GunDelS2" then
        frame_wait = 104
    else
        frame_wait = 134
    end

    -- Wait 8 frames, then stay posed for the attack depending on which chip is used.
    local STARTUP = { 1, 12 }
    local THE_REST = { 1, frame_wait }
    local FRAMES = { STARTUP, THE_REST }

    local action = Action.new(user, "CHARACTER_SHOOT")
    action:set_lockout(ActionLockout.new_animation())
    action:override_animation_frames(FRAMES)
    user:set_counterable(true)

    local ray_of_sun
    action.on_execute_func = function()
        local buster = action:create_attachment("BUSTER")
        local buster_sprite = buster:sprite()
        buster_sprite:set_texture(gunhilt_texture)
        buster_sprite:set_layer(-1)
        buster_sprite:use_root_shader()

        local buster_anim = buster:animation()
        buster_anim:load(gunhilt_anim_path)
        buster_anim:set_state("SPAWN_" .. props.short_name)
        buster_anim:apply(buster:sprite())
        buster_anim:set_playback(Playback.Once)

        buster_anim:on_complete(function()
            buster_anim:set_state("LOOP_" .. props.short_name)
            buster_anim:apply(buster:sprite())
            buster_anim:set_playback(Playback.Loop)
        end)

        action:on_anim_frame(2, function()
            local tile = user:get_tile(user:facing(), 2)
            user:set_counterable (false)

            if tile then
                ray_of_sun = summon_sun(user, props, frame_wait)
                Field.spawn(ray_of_sun, tile)
            end
        end)
    end

    action.on_action_end_func = function(self)
        user:set_counterable(false)
        if ray_of_sun and not ray_of_sun:deleted() then
            ray_of_sun:erase()
        end
    end
    
    return action
end
