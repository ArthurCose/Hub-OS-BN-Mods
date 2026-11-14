local bn_assets = require("BattleNetwork.Assets")

local buster_texture = bn_assets.load_texture("bn4_buster_firearm.png")
local buster_anim_path = bn_assets.fetch_animation_path("bn4_buster_firearm.animation")

local flame_texture = bn_assets.load_texture("bn4_elem_flames.png")
local flame_animation_path = bn_assets.fetch_animation_path("bn4_elem_flames.animation")

local PANELGRAB_TEXTURE = bn_assets.load_texture("panelgrab.png")
local PANELGRAB_ANIM = bn_assets.fetch_animation_path("panelgrab.animation")
local PANEL_SFX = bn_assets.load_audio("panel_change_finish.ogg")

local AUDIO = bn_assets.load_audio("fireburn.ogg")
local BOOSTED_AUDIO = bn_assets.load_audio("panel_change_indicate.ogg")

local function panel_effect(user, fx_tile)
    local artifact = Artifact.new()
    artifact:set_texture(PANELGRAB_TEXTURE)
    artifact:set_facing(user:facing())
    artifact:sprite():set_layer(-1)

    local anim = artifact:animation()
    anim:load(PANELGRAB_ANIM)
    anim:set_state("GRAB")
    anim:on_complete(function()
        fx_tile:set_state(TileState.Normal)
        artifact:erase()
    end)

    Resources.play_audio(PANEL_SFX, AudioBehavior.Overlap)
    Field.spawn(artifact, fx_tile)
end

function card_init(user, props)
    local FRAMES = { { 1, 6 }, { 1, 6 }, { 1, 6 }, { 1, 16 } }
    local empowered = false
    if user:current_tile():state() == TileState.Sand then empowered = true end

    local action = Action.new(user, "CHARACTER_SHOOT")

    action:override_animation_frames(FRAMES)

    action:set_lockout(ActionLockout.new_animation())

    action.on_execute_func = function(self, user)
        user:set_counterable(true)
        local buster = self:create_attachment("BUSTER")
        local buster_sprite = buster:sprite()
        buster_sprite:set_texture(buster_texture)
        buster_sprite:set_layer(-1)
        local buster_anim = buster:animation()

        buster_anim:load(buster_anim_path)
        buster_anim:set_state("SPAWN")
        buster_anim:apply(buster_sprite)
        buster_anim:on_complete(function()
            buster_anim:set_state("LOOP")
            buster_anim:set_playback(Playback.Loop)
        end)

        local buster_point = user:animation():get_point("BUSTER")
        local origin = user:sprite():origin()
        local fire_x = buster_point.x - origin.x + (21 - user:current_tile():width())
        local fire_y = buster_point.y - origin.y
        local hit_props = HitProps.from_card(props, user:context())
        hit_props.flags = hit_props.flags & ~Hit.Blind
        local boost_props = HitProps.from_card(props, user:context())

        self:on_anim_frame(1, function()
            if empowered then
                panel_effect(user, user:current_tile())
                -- audio needs to be looped over a small time when this occurs
                Resources.play_audio(BOOSTED_AUDIO)
            end
        end)

        self:on_anim_frame(2, function()
            user:set_counterable(false)
            Resources.play_audio(AUDIO)

            spawn_spell(user:team(), user:facing(), hit_props, fire_x, fire_y, user:get_tile(user:facing(), 1), true, 1,
                empowered)
        end)

        self:on_anim_frame(3, function()
            if empowered then
                spawn_spell(user:team(), user:facing(), boost_props, fire_x, fire_y, user:get_tile(user:facing(), 1),
                    false, 1, empowered)
            end
        end)
    end

    action.on_action_end_func = function()
        user:set_counterable(false)
    end

    return action
end

function spawn_spell(team, facing, props, fire_x, fire_y, spawn_tile, first_flame, flame_num, empowered)
    if not spawn_tile or spawn_tile:is_edge() then return end

    local fire = Spell.new(team)
    fire:set_facing(facing)

    local INV_REMOVE = HitProps.new(0, Hit.Drain | Hit.PierceInvis, Element.None)

    fire:set_hit_props(props)
    fire:set_texture(flame_texture)
    fire:sprite():set_layer(-3)

    local fire_anim = fire:animation()
    fire_anim:load(flame_animation_path)
    fire_anim:set_state("SAND")
    fire_anim:set_playback(Playback.Loop)

    fire:set_offset(fire_x, fire_y)

    local loop_time = 0
    fire.on_update_func = function(self)
        loop_time = loop_time + 1
        if empowered then self:current_tile():set_state(TileState.Sand) end

        if loop_time == 6 and spawn_tile:get_tile(self:facing(), 1) and not spawn_tile:get_tile(self:facing(), 1):is_edge() then
            if empowered or flame_num < 3 then
                flame_num = flame_num + 1
                spawn_spell(team, facing, props, fire_x, fire_y, spawn_tile:get_tile(self:facing(), 1),
                    first_flame, flame_num, empowered)
            end
        end

        fire:attack_tile()

        if loop_time >= 60 then
            fire:erase()
        end
    end

    fire.on_collision_func = function(self, other)
        local hit_fx = bn_assets.HitParticle.new("BREAK", math.random(-5, 5), math.random(-5, 5) - other:height() / 2)
        Field.spawn(hit_fx, other:current_tile())
    end

    fire.on_attack_func = function(self, other)
        if empowered and first_flame then
            other:hit(INV_REMOVE)
        end
    end

    Field.spawn(fire, spawn_tile)
end
