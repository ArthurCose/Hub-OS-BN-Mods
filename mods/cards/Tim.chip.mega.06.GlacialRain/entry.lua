local bn_assets = require("BattleNetwork.Assets")

local ICICLE_TEXTURE      = Resources.load_texture("icicle.png")
local ICICLE_ANIM_PATH    = _folder_path .. "icicle.animation"
local ICE_PARTICLE_TEXTURE   = Resources.load_texture("ICE_PARTICLE.png")
local ICE_PARTICLE_ANIM_PATH = _folder_path .. "ICE_PARTICLE.animation"
local DROP_SFX            = bn_assets.load_audio("IceBreath.ogg")
local FREEZE_SFX          = bn_assets.load_audio("freeze.ogg")
local POINTER_TEXTURE     = bn_assets.load_texture("pointer.png")
local POINTER_ANIM_PATH   = bn_assets.fetch_animation_path("pointer.animation")
local INDICATE_SFX        = bn_assets.load_audio("indicate.ogg")
local FREEZING_SFX        = Resources.load_audio("freezing.ogg")
local PIXEL_TEXTURE       = Resources.load_texture("pixel.png")

-- falling physics (copied from BattleNetwork.FallingRock)
local function calculate_elevation_after(frame, acc, vel_y)
    return frame * ((frame + 1) / 2 * acc + vel_y)
end

local HIT_HEIGHT          = Tile:height()
local FALL_ACC            = 0.18
local FALL_TIME           = 5 / FALL_ACC
local FALL_INITIAL_HEIGHT = calculate_elevation_after(FALL_TIME, FALL_ACC, 0)
local PARTICLE_ACC        = 0.15

-- ============================================================
-- Config: adjust spawn behavior here
-- ============================================================
local Config = {
    -- which side to drop icicles on
    -- "enemy"   = only tiles owned by the enemy team
    -- "player"  = only tiles owned by the user's team
    -- "neutral" = only Team.Other tiles
    -- "all"     = every non-edge tile
    target_team = "enemy",

    -- chance (0???1) to aim at an occupied tile instead of a random one
    lock_in_chance = 0.30,

    -- length the turn gauge is stretched to
    extended_max_time = 1024,

    -- how long that stretch lasts before the gauge reverts on its own
    extended_duration = 1024,

    -- total frames icicles keep falling after the card activates
    icicle_duration = 1024,

    -- frames between each icicle spawn
    icicle_interval = 45,

    -- chance (0???1) to ice the tile an icicle lands on
    ice_tile_chance = 0.45,
}
-- ============================================================

---@param user Entity
---@param props CardProperties
function card_init(user, props)
    local action = Action.new(user, "CHARACTER_IDLE")
    action:set_lockout(ActionLockout.new_sequence())

    local card_props = CardProperties.new()
    card_props.time_freeze = true
    card_props.prevent_time_freeze_counter = true
    action:set_card_properties(card_props)

    local hud_sprite
    local hud_overlay
    local pointer_anim = Animation.new(POINTER_ANIM_PATH)
    local ov_alpha    = 0
    -- local ov_fading   = false
    local ov_target   = 100

    action.on_execute_func = function(self)
        hud_overlay = Hud:create_node()
        hud_overlay:set_texture(PIXEL_TEXTURE)
        hud_overlay:set_scale(3000, 3000)
        hud_overlay:set_offset(-1500, -1500)
        hud_overlay:set_color_mode(ColorMode.Multiply)
        hud_overlay:set_color(Color.new(15, 116, 255, ov_alpha))

        -- The frame limit reverts max_time on its own, and any other set_max_time call
        -- cancels the limit outright -- once overwritten the extension is simply gone,
        -- so nothing here tracks or restores the previous value.
        local match_time = math.floor(Config.extended_max_time * TurnGauge.progress())
        TurnGauge.set_max_time(Config.extended_max_time, Config.extended_duration)
        TurnGauge.set_time(match_time)

        pointer_anim:set_state("DEFAULT")
        pointer_anim:set_playback(Playback.Loop)
        hud_sprite = Hud:create_node()
        hud_sprite:set_texture(POINTER_TEXTURE)
        hud_sprite:set_offset(120, 12)
        pointer_anim:apply(hud_sprite)

        local damage = props.damage
        local flags  = props.hit_flags
        local hit_props = HitProps.new(
            damage,
            flags,
            props.element,
            user:context(),
            Drag.None
        )
        -- cap any action-blocking status this hit actually carries down to 30f,
        -- but only if its default duration would otherwise be longer than that
        local remaining_blockers = Hit.action_blockers()
        local blocker_flag = 1
        while remaining_blockers ~= 0 do
            if remaining_blockers & 1 ~= 0 and flags & blocker_flag ~= 0 then
                local default_duration = hit_props.status_durations[blocker_flag --[[@as Hit]]]
                    or Hit.duration_for(blocker_flag --[[@as Hit]], 1)
                if default_duration > 30 then
                    hit_props.status_durations[blocker_flag --[[@as Hit]]] = 30
                end
            end
            remaining_blockers = remaining_blockers >> 1
            blocker_flag = blocker_flag << 1
        end
        spawn_icicle_component(user, hit_props)

        local step = action:create_step()
        local loops = 0

        step.on_update_func = function(self)
            pointer_anim:update()
            pointer_anim:apply(hud_sprite)
            ov_alpha = math.min(ov_target, ov_alpha + 6)
            hud_overlay:set_color_mode(ColorMode.Multiply)
            hud_overlay:set_color(Color.new(157, 200, 252, ov_alpha))
        end

        pointer_anim:on_complete(function()
            loops = loops + 1
            if loops == 8 then
                step:complete_step()
            end
            Resources.play_audio(INDICATE_SFX, AudioBehavior.Overlap)
        end)

        Resources.play_audio(INDICATE_SFX, AudioBehavior.Overlap)
        Resources.play_audio(FREEZING_SFX, AudioBehavior.Overlap)
    end

    action.on_action_end_func = function()
        if hud_sprite then
            Hud:remove_node(hud_sprite)
        end
        local fade_comp = user:create_component(Lifetime.ActiveBattle)
        fade_comp.on_update_func = function(self)
            ov_alpha = math.max(0, ov_alpha - 6)
            if hud_overlay then
                hud_overlay:set_color_mode(ColorMode.Multiply)
                hud_overlay:set_color(Color.new(157, 200, 252, ov_alpha))
            end
            if ov_alpha <= 0 then
                if hud_overlay then
                    Hud:remove_node(hud_overlay)
                    hud_overlay = nil
                end
                self:eject()
            end
        end
    end

    return action
end

-- Builds the list of candidate tiles based on Config targeting rules.
---@param user Entity
---@return Tile[]
local function get_candidate_tiles(user)
    local user_team = user:team()
    return Field.find_tiles(function(tile)
        if tile:is_edge() then return false end

        -- team filter
        local tile_team = tile:team()
        if Config.target_team == "enemy" then
            return tile_team ~= user_team
        elseif Config.target_team == "player" then
            return tile_team == user_team
        elseif Config.target_team == "neutral" then
            return tile_team == Team.Other
        else -- "all"
            return true
        end
    end)
end

-- Spawns shatter particles on landing using ice_rock assets.
---@param tile Tile
---@param elevation number
---@param vel_x number
---@param vel_y number
local function spawn_icicle_particle(tile, elevation, state, vel_x, vel_y)
    local artifact = Artifact.new()
    artifact:set_texture(ICE_PARTICLE_TEXTURE)
    artifact:set_never_flip(true)
    artifact:sprite():set_layer(-5)
    artifact:set_elevation(elevation)

    local anim = artifact:animation()
    anim:load(ICE_PARTICLE_ANIM_PATH)
    anim:set_state(state)
    anim:apply(artifact:sprite())

    local ground_time = 0

    artifact.on_update_func = function()
        vel_y = vel_y + PARTICLE_ACC
        local elev = artifact:elevation() - vel_y

        if elev <= 0 then
            elev = 0
            artifact:sprite():set_visible((ground_time / 2) % 2 == 0)
            ground_time = ground_time + 1
        else
            local offset = artifact:offset()
            artifact:set_offset(offset.x + vel_x, offset.y)
        end

        if ground_time > 11 then artifact:erase() end
        artifact:set_elevation(elev)
    end

    Field.spawn(artifact, tile)
end

-- Spawns a single falling icicle on `tile` with full control over the animation.
---@param user_team Team
---@param tile Tile
---@param hit_props HitProps
local function spawn_icicle(user_team, tile, hit_props)
    local icicle = Spell.new(user_team)
    icicle:set_hit_props(hit_props)
    icicle:set_texture(ICICLE_TEXTURE)
    icicle:set_shadow(Shadow.Small)
    icicle:set_never_flip(true)
    icicle:sprite():set_layer(-4)

    local anim = icicle:animation()
    anim:load(ICICLE_ANIM_PATH)
    anim:set_state("DEFAULT")  -- adjust to match state name in icicle.animation
    anim:apply(icicle:sprite())

    icicle:set_elevation(FALL_INITIAL_HEIGHT)

    local vel        = 0
    local wait_frame = 0
    local WAIT_TIME  = 60  -- frames to flicker before dropping (1 second)
    local dropped    = false

    local function on_land()
        local elev = icicle:elevation()
        local function r() return (math.random() - 0.5) * 0.4 end
        spawn_icicle_particle(tile, elev, "ICE_SMALL_1", -0.85 + r(), -2.5 + r())
        spawn_icicle_particle(tile, elev, "ICE_SMALL_2",  0.0  + r(), -3.0 + r())
        spawn_icicle_particle(tile, elev, "ICE_SMALL_3",  0.85 + r(), -2.2 + r())
        Resources.play_audio(FREEZE_SFX, AudioBehavior.Overlap)
        Resources.play_audio(FREEZE_SFX, AudioBehavior.Overlap)

        if math.random() < Config.ice_tile_chance then
            tile:set_state(TileState.Ice)
        end
    end

    icicle.on_update_func = function()
        if wait_frame < WAIT_TIME then
            wait_frame = wait_frame + 1
            icicle:sprite():set_visible(math.floor(wait_frame / 4) % 2 == 0)
            return
        end

        icicle:sprite():set_visible(true)
        tile:set_highlight(Highlight.Solid)
        if not dropped then
            dropped = true
            Resources.play_audio(DROP_SFX, AudioBehavior.Overlap)
        end
        vel = vel + FALL_ACC
        local elevation = icicle:elevation()
        icicle:set_elevation(elevation - vel)

        if elevation < HIT_HEIGHT then
            icicle:current_tile():attack_entities(icicle)
        end

        if elevation <= 0 then
            if icicle:current_tile():is_walkable() then
                on_land()
            end
            icicle:erase()
        end
    end

    icicle.on_collision_func = function()
        local elev = icicle:elevation()
        local function r() return (math.random() - 0.5) * 0.4 end
        spawn_icicle_particle(tile, elev, "ICE_SMALL_1", -0.85 + r(), -2.5 + r())
        spawn_icicle_particle(tile, elev, "ICE_SMALL_2",  0.0  + r(), -3.0 + r())
        spawn_icicle_particle(tile, elev, "ICE_SMALL_3",  0.85 + r(), -2.2 + r())
        Resources.play_audio(FREEZE_SFX, AudioBehavior.Overlap)
        local particle = bn_assets.HitParticle.new("AQUA", 0, -elev)
        Field.spawn(particle, icicle:current_tile())
        icicle:erase()
    end

    Field.spawn(icicle, tile)
end

-- Attaches a component to `player` that drives the icicle-drop loop.
---@param player Entity
---@param hit_props HitProps
function spawn_icicle_component(player, hit_props)
    if not player or player:deleted() then return end

    local function pick_occupied_tile(tiles, owner)
        local occupied = {}
        for _, t in ipairs(tiles) do
            t:find_characters(function(c)
                if c:hittable() and c:team() ~= owner:team() then
                    occupied[#occupied + 1] = t
                end
                return false
            end)
        end
        if #occupied > 0 then
            return occupied[math.random(#occupied)]
        end
    end

    local function pick_random_tile(tiles, rsv)
        local unreserved = {}
        for _, t in ipairs(tiles) do
            local key = t:x() .. "," .. t:y()
            if not rsv[key] then
                unreserved[#unreserved + 1] = t
            end
        end
        if #unreserved == 0 then
            for k in pairs(rsv) do rsv[k] = nil end
            unreserved = tiles
        end
        local tile = unreserved[math.random(#unreserved)]
        rsv[tile:x() .. "," .. tile:y()] = true
        return tile
    end

    local candidates = {}
    local reserved   = {}
    local frame      = 0

    local comp = player:create_component(Lifetime.ActiveBattle)

    comp.on_update_func = function(self)
        if player:deleted() then
            self:eject()
            return
        end

        frame = frame + 1

        if frame >= Config.icicle_duration then
            self:eject()
            return
        end

        if frame == 1 or frame % Config.icicle_interval == 0 then
            candidates = get_candidate_tiles(player)

            if #candidates > 0 then
                local tile
                if math.random() < Config.lock_in_chance then
                    tile = pick_occupied_tile(candidates, player)
                end
                tile = tile or pick_random_tile(candidates, reserved)
                spawn_icicle(player:team(), tile, hit_props)
            end
        end
    end
end
