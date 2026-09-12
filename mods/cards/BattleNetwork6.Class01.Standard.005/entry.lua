---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local ATTACHMENT_TEXTURE = bn_assets.load_texture("vulcan_attachment.png")
local ATTACHMENT_ANIM_PATH = bn_assets.fetch_animation_path("vulcan_attachment.animation")

local VULCAN_IMPACT_TEXTURE = bn_assets.load_texture("vulcan_impact.png")
local VULCAN_IMPACT_ANIM_PATH = bn_assets.fetch_animation_path("vulcan_impact.animation")

local SFX = bn_assets.load_audio("vulcan.ogg")

local TAG_PREFIX = "VULCANDATA:"

---@param s string
---@param separator string
local function read_until(s, separator)
    local start_index, end_index = s:find(separator)
    return s:sub(1, start_index - 1), s:sub(end_index + 1)
end

---Parses a tag with the format `VULCANDATA:SHOTS#_ANIMATED#_STATE`
---SHOTS# is the number of attacks the vulcan performs
---ANIMATED# is the number of attacks the vulcan _seems_ to perform
---STATE is the animation state for the vulcan attachment, relevant values are "Vulcan1", "Vulcan2", "Vulcan3", "SuprVulc", and "DarkVulc"
---`*` is processed as either -infinity or infinity.
---@param tag string
---@return number shots, number shots_animated, string anim_state
local function data_from_tag(tag)
    local shots, shots_animated, anim_state

    local remaining_tag = tag:sub(#TAG_PREFIX + 1)
    local value_str

    value_str, remaining_tag = read_until(remaining_tag, "_")
    shots = tonumber(string.match(value_str, "%d+")) or 3

    value_str, remaining_tag = read_until(remaining_tag, "_")
    shots_animated = tonumber(string.match(value_str, "%d+")) or 4

    anim_state = tostring(remaining_tag) or "Vulcan1"

    return shots, shots_animated, anim_state
end

---@param team Team
---@param direction Direction
---@param tile Tile
---@param hit_props HitProps
local function spawn_vulcan_attack(team, direction, tile, hit_props)
    local hit_tiles = { tile }

    if not tile:is_edge() then
        hit_tiles[2] = tile:get_tile(direction, 1)
    end

    for _, new_tile in ipairs(hit_tiles) do
        local spell = Spell.new(team)
        spell:set_hit_props(hit_props)
        spell.on_update_func = function(spell)
            spell:attack_tile()
            spell:delete()
        end
        spell.on_attack_func = function(_, other)
            local hit_artifact = bn_assets.HitParticle.new("PEASHOT")
            hit_artifact:set_offset(
                math.random(-24, 24),
                math.random(-32, -16)
            )
            Field.spawn(hit_artifact, spell:current_tile())
        end

        Field.spawn(spell, new_tile)
    end
end

---@param user Entity
local function find_hittable_tile_ahead(user)
    local facing = user:facing()
    local tile = user:get_tile(facing, 1)

    local found_hittable = false

    ---@param e Entity
    local hittable_test = function(e)
        if not e:is_team(user) and e:hittable() and not e:intangible() then
            found_hittable = true
        end
        return false
    end

    while tile do
        tile:find_characters(hittable_test)

        if found_hittable then
            return tile
        end

        tile:find_obstacles(hittable_test)

        if found_hittable then
            return tile
        end

        tile = tile:get_tile(facing, 1)
    end
end

function card_init(user, props)
    local hit_props = HitProps.from_card(props, user:context())

    local action = Action.new(user, "CHARACTER_SHOOT")
    local state_suffix = props.short_name
    local shots_animated = 1
    local hits = 0
    local data_tag

    for _, tag in ipairs(props.tags) do
        if string.find(tag, "VULCANDATA") then
            data_tag = tag
            break
        end
    end

    if data_tag then
        hits, shots_animated, state_suffix = data_from_tag(data_tag)
    else
        if props.short_name == "Vulcan1" then
            shots_animated = 4
            hits = 3
        elseif props.short_name == "Vulcan2" then
            shots_animated = 5
            hits = 4
        elseif props.short_name == "Vulcan3" then
            shots_animated = 6
            hits = 5
        elseif props.short_name == "SuprVulc" then
            shots_animated = 17
            hits = 10
        elseif props.short_name == "DarkVulc" then
            shots_animated = 36
            hits = 24
        end
    end

    local vulcan_direction = user:facing()
    local f_padding = { 1, 2 }
    local frames = {}

    for i = 1, 7 do
        frames[i] = f_padding
    end

    local f_flash = { 2, 2 }
    local f_between = { 3, 3 }

    for _ = 1, shots_animated, 1 do
        table.insert(frames, 3, f_between)
        table.insert(frames, 3, f_flash)
    end

    action:override_animation_frames(frames)

    action:set_lockout(ActionLockout.new_animation())
    action.on_execute_func = function()
        local attachment = action:create_attachment("BUSTER")
        local attachment_sprite = attachment:sprite()
        attachment_sprite:set_texture(ATTACHMENT_TEXTURE)
        attachment_sprite:set_layer(-2)
        attachment_sprite:use_root_shader()

        local attachment_animation = attachment:animation()
        attachment_animation:load(ATTACHMENT_ANIM_PATH)
        attachment_animation:set_state("SPAWN_" .. state_suffix)

        user:set_counterable(true)

        action:on_anim_frame(2, function()
            attachment_animation:set_state("ATTACK_" .. state_suffix)
            attachment_animation:set_playback(Playback.Loop)
        end)

        for i = 1, hits, 1 do
            action:on_anim_frame(i * 3, function()
                Resources.play_audio(SFX)
                local hit_tile = find_hittable_tile_ahead(user)

                if not hit_tile then
                    return
                end

                -- Impact effect
                local facing = user:facing()

                local impact_artifact = Artifact.new()
                impact_artifact:set_facing(facing)
                impact_artifact:set_texture(VULCAN_IMPACT_TEXTURE)
                impact_artifact:set_layer(-3)
                impact_artifact:set_elevation(math.random(16, 32))

                local impact_anim = impact_artifact:animation()
                impact_anim:load(VULCAN_IMPACT_ANIM_PATH)
                impact_anim:set_state("IMPACT")
                impact_anim:on_complete(function()
                    impact_artifact:delete()
                end)

                Field.spawn(impact_artifact, hit_tile)

                -- Hit particle
                spawn_vulcan_attack(user:team(), vulcan_direction, hit_tile, hit_props)
            end)
        end

        action:on_anim_frame(5, function()
            user:set_counterable(false)
        end)

        action:on_anim_frame(#frames - 5, function()
            --show lag animation for last 5 overriden frames
            attachment_animation:set_state("END_" .. state_suffix)
        end)
    end

    action.on_action_end_func = function()
        user:set_counterable(false)
    end

    return action
end
