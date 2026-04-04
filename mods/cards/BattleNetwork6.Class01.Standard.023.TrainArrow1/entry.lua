local bn_assets = require("BattleNetwork.Assets")

local attachment_texture = bn_assets.load_texture("bn6_bow_buster.png")
local attachment_animation_path = bn_assets.fetch_animation_path("bn6_bow_buster.animation")

local audio = bn_assets.load_audio("train_arrow.ogg")

---@param delay number
local function create_arrow(delay)
    local arrow = Spell.new()
    arrow:set_shadow(Shadow.Small)
    arrow:show_shadow(true)
    arrow:set_layer(1)

    local arrow_sprite = arrow:sprite()
    local arrow_anim = arrow:animation()

    arrow_sprite:set_texture(attachment_texture)
    arrow_anim:load(attachment_animation_path)

    arrow_anim:set_state("ARROW")

    delay = math.max(delay, 1)

    arrow.on_update_func = function(self)
        self:attack_tile()

        delay = delay - 1
        if delay > 0 then return end
        if delay == 0 then Resources.play_audio(audio) end
        if self:is_moving() then return end

        local dest = arrow:get_tile(arrow:facing(), 1)
        if not dest then
            self:erase()
            return
        end

        self:slide(dest, 6)
    end

    arrow.on_collision_func = function(self, other)
        self:erase()
    end

    arrow.on_attack_func = function(self, other)
        local hit = bn_assets.HitParticle.new("AQUA", math.random(-1, 1), math.random(-1, 1))
        Field.spawn(hit, other:current_tile())
        self:erase()
    end

    return arrow
end

function card_init(user, props)
    local action = Action.new(user, "CHARACTER_SHOOT")

    local frames = { { 1, 24 }, { 1, 36 } }

    action:override_animation_frames(frames)

    action.on_execute_func = function(self, user)
        local hit_props = HitProps.from_card(
            props,
            user:context()
        )

        local facing = user:facing()

        local attachment = self:create_attachment("BUSTER")

        local attachment_sprite = attachment:sprite()
        attachment_sprite:set_texture(attachment_texture)
        attachment_sprite:set_layer(-2)
        attachment_sprite:use_root_shader()

        local attachment_animation = attachment:animation()
        attachment_animation:load(attachment_animation_path)
        attachment_animation:set_state("START")

        user:set_counterable(true)

        local team = user:team()

        local buster_point = user:animation():get_point("BUSTER")
        local origin = user:sprite():origin()
        local arrow_elevation = origin.y - buster_point.y

        ---@type Tile?
        local check_tile = user:get_tile(user:facing(), 1)
        local arrows = 0

        while check_tile ~= nil do
            if check_tile:is_edge() then break end

            if #check_tile:find_obstacles(function(obs) return obs:hittable() end) > 0 then break end
            if #check_tile:find_characters(function(c) return not c:is_team(team) and c:hittable() end) > 0 then break end

            local delay = 16 - 4 * arrows
            arrows = arrows + 1

            local arrow = create_arrow(delay)
            arrow:set_team(user:team())
            arrow:set_facing(facing)
            arrow:set_elevation(arrow_elevation)
            arrow:set_hit_props(hit_props)
            Field.spawn(arrow, check_tile)

            check_tile = check_tile:get_tile(user:facing(), 1)
        end

        attachment_animation:on_complete(function()
            user:set_counterable(false)
        end)

        action:on_anim_frame(2, function()
            attachment_animation:set_state("SHOOT")
            local arrow = create_arrow(0)
            arrow:set_team(user:team())
            arrow:set_facing(facing)
            arrow:set_elevation(arrow_elevation)
            arrow:set_hit_props(hit_props)
            Field.spawn(arrow, user:current_tile())
        end)
    end


    action.on_action_end_func = function()
        user:set_counterable(false)
    end

    return action
end
