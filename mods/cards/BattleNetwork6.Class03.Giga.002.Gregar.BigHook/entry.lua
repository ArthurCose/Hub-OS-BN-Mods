---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.field_math
local FieldMath = require("dev.konstinople.library.field_math")

local PIXEL_TEXTURE = bn_assets.load_texture("pixel.png")

local DUO_SWING_SFX = bn_assets.load_audio("bighook_swing.ogg")

local FIST_TEXTURE = Resources.load_texture("duo_hook.grayscale.png")
local FIST_BASE_PALETTE = Resources.load_texture("duo_hook.palette.png")
local FIST_DARK_PALETTE = Resources.load_texture("duo_hook.palette.dark.png")
local FIST_ANIM_PATH = "duo_hook.animation"

local function spawn_flash()
    local artifact = Artifact.new()
    artifact:set_texture(PIXEL_TEXTURE)

    local sprite = artifact:sprite()
    sprite:set_origin(0.5, 0.5)

    local l = Field.width() * Field.height() * 250
    sprite:set_size(l, l)

    local flash_color = Resources.white_flash_color()
    sprite:set_color(flash_color)
    sprite:set_color_mode(ColorMode.Multiply)

    local time = 0
    artifact.on_update_func = function()
        time = time + 1

        sprite:set_color(flash_color)
        sprite:set_color_mode(ColorMode.Multiply)

        sprite:set_visible(time // 3 % 2 == 0)

        if time == 9 then
            artifact:delete()
        end
    end

    Field.spawn(artifact, 0, 0)
end

---@param base Entity
local function create_ghost(base)
    local spell = Spell.new()
    spell:set_facing(base:facing())
    spell:copy_sprite_tree(base)
    spell:set_palette(FIST_DARK_PALETTE)

    local offset = base:movement_offset()
    spell:set_movement_offset(offset.x, offset.y)
    spell:set_elevation(base:elevation())

    spell:hide()

    local time = 0
    spell.on_update_func = function()
        spell:sprite():set_visible(time // 2 % 2 == 1)

        time = time + 1

        if time == 15 then
            spell:delete()
        end

        spell:set_movement_offset(offset.x, offset.y)
    end

    Field.spawn(spell, base:current_tile())
end


---@param fist Entity
---@param global_x number
---@param global_y number
local function apply_global_offset(fist, global_x, global_y)
    if fist:facing() == Direction.Left then
        global_x = Field.width() * Tile:width() - global_x
    end

    local tile = FieldMath.global_to_tile_clamped(global_x, global_y)
    tile:add_entity(fist)

    local relative_x, relative_y = FieldMath.global_to_relative(tile, global_x, global_y)
    fist:set_movement_offset(relative_x, relative_y)
end

---@param fist Entity
---@param global_x number
---@param global_y number
local function highlight_and_attack(fist, global_x, global_y)
    if fist:facing() == Direction.Left then
        global_x = Field.width() * Tile:width() - global_x
    end

    local left = FieldMath.global_to_tile_clamped(global_x - Tile:width() // 2, global_y)
    local right = FieldMath.global_to_tile_clamped(global_x + Tile:width() // 2, global_y)

    fist:attack_tile(left)
    fist:attack_tile(right)

    left:set_highlight(Highlight.Solid)
    right:set_highlight(Highlight.Solid)
end

---@param user Entity
---@param state string
---@param hit_props HitProps
---@param global_offset_fn fun(time: number): number, number
local function create_fist(user, state, hit_props, global_offset_fn)
    local fist = Spell.new(user:team())
    fist:set_facing(user:facing())
    fist:set_hit_props(hit_props)
    fist:set_texture(FIST_TEXTURE)
    fist:set_palette(FIST_BASE_PALETTE)
    fist:set_layer(-1)

    local animation = fist:animation()
    animation:load(FIST_ANIM_PATH)
    animation:set_state(state)

    fist.on_spawn_func = function()
        apply_global_offset(fist, global_offset_fn(0))
        Resources.play_audio(DUO_SWING_SFX)
    end

    local time = 0
    fist.on_update_func = function()
        local global_x, global_y = global_offset_fn(time)
        apply_global_offset(fist, global_x, global_y)
        highlight_and_attack(fist, global_x, global_y)

        if time % 6 == 0 then
            create_ghost(fist)
        end

        time = time + 1
    end

    fist.on_attack_func = function(_, other)
        spawn_flash()

        local particle = bn_assets.HitParticle.new("BREAK")
        local offset = other:movement_offset()
        particle:set_offset(
            offset.x + math.random(-24, 24),
            offset.y + math.random(-other:height(), 0)
        )
        Field.spawn(particle, other:current_tile())
    end

    return fist
end

local function resolve_inner_offset(time)
    local radius = 150

    local angles_per_frame = -math.pi / 50
    local angle = time * angles_per_frame - 3.6 * angles_per_frame

    return
        math.cos(angle) * radius + 50,
        math.sin(angle) * radius + (Field.height() / 2 + 0.5) * Tile:height()
end

local function resolve_outer_offset(time)
    local radius = 150

    local angles_per_frame = math.pi / 50
    local angle = time * angles_per_frame - 15 * angles_per_frame

    return
        math.cos(angle) * radius + 98,
        math.sin(angle) * radius + (Field.height() / 2 + 0.5) * Tile:height()
end

---@param user Entity
function card_init(user, props)
    local action = Action.new(user)
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
        local hit_props = HitProps.from_card(props, user:context())

        local time = 0

        local inner_fist = create_fist(user, "UP", hit_props, resolve_inner_offset)
        Field.spawn(inner_fist, 0, 0)

        local outer_fist

        local step = action:create_step()
        step.on_update_func = function()
            time = time + 1

            if time == 20 then
                outer_fist = create_fist(user, "DOWN", hit_props, resolve_outer_offset)
                Field.spawn(outer_fist, 0, 0)
            elseif time == 24 then
                inner_fist:delete()
            elseif time == 40 then
                outer_fist:delete()
            elseif time == 64 then
                step:complete_step()
            end
        end
    end

    return action
end
