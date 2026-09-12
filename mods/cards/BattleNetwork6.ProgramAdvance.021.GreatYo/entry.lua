local bn_helpers = require("BattleNetwork.Assets")

local buster_texture = bn_helpers.load_texture("yoyo_buster.png")
local yoyo_texture = bn_helpers.load_texture("yoyo_projectile.png")

local buster_animation_path = bn_helpers.fetch_animation_path("yoyo_buster.animation")
local yoyo_animation_path = bn_helpers.fetch_animation_path("yoyo_projectile.animation")

local yoyo_sfx = bn_helpers.load_audio("yoyo_sfx.ogg")

function card_init(user, props)
    local action = Action.new(user, "CHARACTER_SHOOT")

    action:set_lockout(ActionLockout.new_async(60))
    local FRAMES = { { 1, 1 }, { 1, 4 }, { 1, 7 }, { 1, 2 }, { 1, 26 }, { 1, 7 }, { 1, 7 }, { 1, 7 }, { 1, 2 } }
    action:override_animation_frames(FRAMES)

    local stop = false

    ---@param user Entity
    ---@param props CardProperties
    local function create_attack(spawn_tile)
        if spawn_tile:is_edge() then return end
        local team = user:team()
        local facing = user:facing()

        local spell = Spell.new(team)
        spell:set_facing(facing)
        spell:set_hit_props(
            HitProps.from_card(props, user:context())
        )

        local sprite = spell:sprite()
        sprite:set_texture(yoyo_texture)

        local animation = spell:animation()
        animation:load(yoyo_animation_path)
        animation:set_state("DEFAULT")
        animation:set_playback(Playback.Loop)
        animation:apply(sprite)

        local activity_timer = 0
        local slide_timer = 8
        local wait_timer = 0
        local wait_timer_goal = 40
        local returning = false
        local direction = facing

        local disabled = false

        spell.on_collision_func = function()
            stop = true
            disabled = true
        end

        spell.on_update_func = function(self)
            local tile = self:current_tile()

            if activity_timer % slide_timer == 0 then
                disabled = false
            end

            if not disabled then
                self:attack_tile()
                tile:set_highlight(Highlight.Solid)
            end

            if self:is_moving() then
                return
            end

            if stop == true and tile == spawn_tile then
                self:erase()
                return
            end

            if tile:get_tile(self:facing(), 1):is_edge() and not stop then
                stop = true
            elseif stop and not returning then
                wait_timer = wait_timer + 1

                if wait_timer >= wait_timer_goal then
                    direction = Direction.reverse(direction)
                    returning = true
                end
            else
                local destination_tile = self:get_tile(direction, 1)

                self:slide(destination_tile, slide_timer)
            end

            activity_timer = activity_timer + 1
        end

        Field.spawn(spell, spawn_tile)
    end

    action.on_execute_func = function(self, user)
        local buster_attachment = self:create_attachment("BUSTER")
        local buster_sprite = buster_attachment:sprite()
        buster_sprite:set_texture(buster_texture)
        buster_sprite:set_layer(-2)
        buster_sprite:use_root_shader()

        local buster_animation = buster_attachment:animation()
        buster_animation:load(buster_animation_path)
        buster_animation:set_state("DEFAULT")

        self:on_anim_frame(1, function()
            user:set_counterable(true)
        end)

        self:on_anim_frame(2, function()
            local tile = user:get_tile(user:facing(), 1)
            create_attack(tile)
            create_attack(tile:get_tile(Direction.Up, 1))
            create_attack(tile:get_tile(Direction.Down, 1))
            Resources.play_audio(yoyo_sfx)
        end)

        self:on_anim_frame(4, function()
            user:set_counterable(false)
        end)
    end

    action.on_action_end_func = function()
        user:set_counterable(false)
    end

    return action
end
