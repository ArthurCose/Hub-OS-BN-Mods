local bn_assets = require("BattleNetwork.Assets")

local buster_texture = bn_assets.load_texture("bn6_flame_buster.png")
local buster_anim_path = bn_assets.fetch_animation_path("bn6_flame_buster.animation")

local flame_texture = bn_assets.load_texture("bn6_flame_thrower.png")
local flame_animation_path = bn_assets.fetch_animation_path("bn6_flame_thrower.animation")

local hit_texture = bn_assets.load_texture("bn6_hit_effects.png")
local hit_anim_path = bn_assets.fetch_animation_path("bn6_hit_effects.animation")

local AUDIO = bn_assets.load_audio("flamethrower.ogg")

function card_init(user, props)
    local action = Action.new(user, "CHARACTER_SHOOT")
    local tile_array = {}
    local frames = { { 1, 35 } }
    action:override_animation_frames(frames)
    action:set_lockout(ActionLockout.new_animation())
    action.on_execute_func = function(self, user)
        local buster = self:create_attachment("BUSTER")
        local buster_sprite = buster:sprite()
        buster_sprite:set_texture(user:texture())
        buster_sprite:set_layer(-2)
        buster_sprite:use_root_shader()

        buster_sprite:set_texture(buster_texture)
        buster_sprite:set_layer(-2)

        local buster_anim = buster:animation()
        buster_anim:load(buster_anim_path)
        buster_anim:set_state("0")
        buster_anim:apply(buster_sprite)

        -- spawn first flame
        Resources.play_audio(AUDIO)

        create_flame_spell(user, props, user:get_tile(user:facing(), 1))

        local time = 0
        action.on_update_func = function()
            time = time + 1

			if time % 16 == 0 then
              Resources.play_audio(AUDIO)
            end

            if time == 7 then
                local tile = user:get_tile(user:facing(), 2)
                local up_tile = user:get_tile(user:facing(), 2):get_tile(Direction.Up, 1)
                local down_tile = user:get_tile(user:facing(), 2):get_tile(Direction.Down, 1)
                if tile then create_flame_spell(user, props, tile) end
                if up_tile then create_flame_spell(user, props, up_tile) end
                if down_tile then create_flame_spell(user, props, down_tile) end
            elseif time == 14 then
                local tile = user:get_tile(user:facing(), 3)
                local up_tile = user:get_tile(user:facing(), 3):get_tile(Direction.Up, 1)
                local down_tile = user:get_tile(user:facing(), 3):get_tile(Direction.Down, 1)
                if tile then create_flame_spell(user, props, tile) end
                if up_tile then create_flame_spell(user, props, up_tile) end
                if down_tile then create_flame_spell(user, props, down_tile) end
            end
        end
    end

    return action
end

function create_flame_spell(user, props, spawn_tile)
    if not spawn_tile or spawn_tile:is_edge() then return end
    local spell = Spell.new(user:team())

    spell:set_facing(user:facing())
    spell:set_hit_props(HitProps.from_card(props, user:context()))
    spell:set_texture(flame_texture)
    spell:set_tile_highlight(Highlight.Solid)

    local animation = spell:animation()

    animation:load(flame_animation_path)
    animation:set_state("0")
    animation:set_playback(Playback.Loop)

    local sprite = spell:sprite()
    sprite:set_layer(-2)

    local buster_point = user:animation():get_point("BUSTER")
    local origin = user:sprite():origin()
    local fire_x = buster_point.x - origin.x + 21 - Tile:width()
    local fire_y = buster_point.y - origin.y

    spell:set_offset(fire_x, fire_y)

    local time = 0

    spell.on_update_func = function(self)
        if time == 60 then
            animation:set_state("1")
            animation:on_complete(function()
                if self:current_tile():state() == TileState.Cracked then
                  self:current_tile():set_state(TileState.Broken)
                else 
                  self:current_tile():set_state(TileState.Cracked)
                end
                spell:erase()
            end)
        end

        self:attack_tile()

        time = time + 1
    end

    spell.on_collision_func = function(self, other)
        local hit_fx = bn_assets.HitParticle.new("FIRE", math.random(-10, 10), math.random(-10, 10) - other:height() / 2)
        Field.spawn(hit_fx, other:current_tile())
    end

    Field.spawn(spell, spawn_tile)
end