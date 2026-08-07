-- FreezeMan: https://www.youtube.com/watch?v=tbKmvL2IMjw&t=1797s

---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE   = Resources.load_texture("navi_freezeman.png")
local NAVI_ANIM_PATH = _folder_path .. "navi_freezeman.animation"

local ICICLE_TEXTURE   = Resources.load_texture("icicle.png")
local ICICLE_ANIM_PATH = _folder_path .. "icicle.animation"

local APPEAR_SFX    = Resources.load_audio("appear.ogg")
local LAND_SFX      = Resources.load_audio("icicle_land.ogg")
local ICEBREATH_SFX = Resources.load_audio("fast_freeze.ogg")
local HIT_SFX       = bn_assets.load_audio("hit_impact.ogg")

local shadow = bn_assets.load_texture("navi_shadow.png")

-- ============================================================
-- Config
-- ============================================================
local ICICLE_COUNT   = 8    -- number of icicles to rain down
local SPAWN_STAGGER  = 20    -- frames between each icicle spawn
-- ============================================================

-- falling physics (copied from BattleNetwork.FallingRock / GlacialRain)
local function calculate_elevation_after(frame, acc, vel_y)
    return frame * ((frame + 1) / 2 * acc + vel_y)
end

local HIT_HEIGHT          = Tile:height()
local FALL_ACC            = 0.18
local FALL_TIME           = 5 / FALL_ACC
local FALL_INITIAL_HEIGHT = calculate_elevation_after(FALL_TIME, FALL_ACC, 0)

-- Spawns a single falling icicle on `tile`. Calls `on_done` once it lands/erases.
---@param user_team Team
---@param tile Tile
---@param hit_props HitProps
---@param on_done fun()
local function spawn_icicle(user_team, tile, hit_props, on_done)
    local icicle = Spell.new(user_team)
    icicle:set_hit_props(hit_props)
    icicle:set_texture(ICICLE_TEXTURE)
    icicle:set_shadow(Shadow.Small)
    icicle:set_never_flip(true)
    icicle:sprite():set_layer(-4)

    local anim = icicle:animation()
    anim:load(ICICLE_ANIM_PATH)
    anim:set_state("DEFAULT")
    anim:apply(icicle:sprite())

    icicle:set_elevation(FALL_INITIAL_HEIGHT)

    local vel          = 0
    local finished     = false
    local grounded     = false
    local ground_timer = 0
    local SHAKE_TIME   = 10  -- frames the icicle shakes on landing
    local SHAKE_AMOUNT = 2  -- pixels shaken left/right
    local STAY_TIME    = 15 -- frames the icicle sits on the ground
    local FLICKER_TIME = 20 -- frames it flickers before vanishing

    local function finish()
        if finished then return end
        finished = true
        on_done()
    end

    local function on_land()
        Resources.play_audio(LAND_SFX, AudioBehavior.Overlap)
    end

    icicle.on_update_func = function()
        if grounded then
            ground_timer = ground_timer + 1
            if ground_timer <= SHAKE_TIME then
                -- shake left/right on landing
                local dir = (ground_timer % 2 == 0) and SHAKE_AMOUNT or -SHAKE_AMOUNT
                icicle:set_offset(dir, 0)
                icicle:sprite():set_visible(true)
            elseif ground_timer <= STAY_TIME then
                icicle:set_offset(0, 0)
                icicle:sprite():set_visible(true)
            elseif ground_timer <= STAY_TIME + FLICKER_TIME then
                icicle:sprite():set_visible(math.floor(ground_timer / 2) % 2 == 0)
            else
                icicle:erase()
                finish()
            end
            return
        end

        tile:set_highlight(Highlight.Solid)
        vel = vel + FALL_ACC
        local elevation = icicle:elevation()
        icicle:set_elevation(elevation - vel)

        if elevation < HIT_HEIGHT then
            icicle:current_tile():attack_entities(icicle)
        end

        if elevation <= 0 then
            icicle:set_elevation(0)
            grounded = true
            on_land()
        end
    end

    icicle.on_collision_func = function()
        local rx = math.random(-16, 16)
        local ry = math.random(-16, 16)
        local particle = bn_assets.HitParticle.new("AQUA", rx, -icicle:elevation() + ry)
        Field.spawn(particle, icicle:current_tile())
        Resources.play_audio(HIT_SFX, AudioBehavior.Overlap)
        icicle:erase()
        finish()
    end

    Field.spawn(icicle, tile)
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
    local action = Action.new(user)
    action:set_lockout(ActionLockout.new_sequence())
    action:create_step()

    local previously_visible
    local navi ---@type Entity
    local navi_animation ---@type Animation

    action.on_execute_func = function()
        previously_visible = user:sprite():visible()

        local spawn_tile = user:current_tile()

        navi = Artifact.new(user:team())
        navi:set_shadow(shadow)
        navi:set_facing(user:facing())
        navi:sprite():set_texture(NAVI_TEXTURE)
        navi_animation = navi:animation()
        navi_animation:load(NAVI_ANIM_PATH)
        navi:hide()

        local hit_props = HitProps.from_card(props, user:context())

        -- Rains ICICLE_COUNT icicles along a telegraphed line: for each enemy, its
        -- own tile plus the tiles directly in front of and behind it (clamped to
        -- the enemy field). Guarantees every enemy is hit. Calls `on_all_landed`.
        local function rain_icicles(on_all_landed)
            local total = ICICLE_COUNT

            local enemies = Field.find_characters(function(c)
                return c:team() ~= user:team() and c:hittable()
            end)

            -- build the unique set of line tiles
            local line_tiles = {}
            local seen = {}
            local function add_tile(t)
                if not t or t:is_edge() then return end
                local key = t:x() .. "," .. t:y()
                if seen[key] then return end
                seen[key] = true
                line_tiles[#line_tiles + 1] = t
            end

            for _, enemy in ipairs(enemies) do
                local et = enemy:current_tile()
                if et then
                    local ex, ey = et:x(), et:y()
                    -- the opponent's tile plus the tiles directly in front of and
                    -- behind it; edge/player-side neighbors are dropped, which
                    -- naturally clamps the line at the front/back of the field
                    for dx = -1, 1 do
                        local t = Field.tile_at(ex + dx, ey)
                        if t and not t:is_edge() and t:team() ~= user:team() then
                            add_tile(t)
                        end
                    end
                end
            end

            -- no enemies (or no line tiles): fall back to random enemy-owned tiles
            if #line_tiles == 0 then
                line_tiles = Field.find_tiles(function(tile)
                    return not tile:is_edge() and tile:team() ~= user:team()
                end)
            end

            if #line_tiles == 0 then
                on_all_landed()
                return
            end

            -- order: each line tile at least once (shuffled), then random fills
            local order = {}
            for i = 1, #line_tiles do order[i] = line_tiles[i] end
            for i = #order, 2, -1 do
                local j = math.random(i)
                order[i], order[j] = order[j], order[i]
            end
            for i = #line_tiles + 1, total do
                order[i] = line_tiles[math.random(#line_tiles)]
            end

            local landed = 0
            local function on_icicle_done()
                landed = landed + 1
                if landed >= total then
                    on_all_landed()
                end
            end

            -- stagger the spawns using a driver component on the navi, after an
            -- initial delay before the first icicle
            local RAIN_DELAY = 30
            local index = 0
            local frame = 0
            local driver = navi:create_component(Lifetime.Scene)
            driver.on_update_func = function(self)
                if frame < RAIN_DELAY then
                    frame = frame + 1
                    return
                end
                if (frame - RAIN_DELAY) % SPAWN_STAGGER == 0 then
                    index = index + 1
                    local tile = order[index]
                    if tile then
                        spawn_icicle(user:team(), tile, hit_props, on_icicle_done)
                    else
                        on_icicle_done() -- keep the count moving so we never hang
                    end
                    if index >= total then
                        self:eject()
                    end
                end
                frame = frame + 1
            end
        end

        -- swap the player out, then bring FreezeMan in (jingle plays as FreezeMan enters)
        ChipNaviLib.exit(user, function()
            ChipNaviLib.delay_for_swap(function()
                Resources.play_audio(APPEAR_SFX, AudioBehavior.Default)
                ChipNaviLib.enter(navi, function()
            -- one pass of idle
            navi_animation:set_state("CHARACTER_IDLE")
            navi_animation:on_complete(function()
                -- raise the barrier
                navi_animation:set_state("FREEZE_BARRIER")
                navi_animation:on_complete(function()
                    -- barrier fully formed, settle into idle
                    Resources.play_audio(ICEBREATH_SFX, AudioBehavior.Default)
                    navi_animation:set_state("FREEZE_BARRIER_IDLE")
                    navi_animation:set_playback(Playback.Once)
                    navi_animation:on_complete(function()
                        -- glare
                        navi_animation:set_state("FREEZE_BARRIER_GLARE")
                        navi_animation:on_complete(function()
                            -- hold on idle while icicles rain down
                            navi_animation:set_state("FREEZE_BARRIER_IDLE")
                            navi_animation:set_playback(Playback.Loop)

                            rain_icicles(function()
                            -- retract the barrier, then swap back out
                            navi_animation:set_state("FREEZE_BARRIER_RETRACT")
                            navi_animation:set_playback(Playback.Once)
                            navi_animation:on_complete(function()
                                -- settle back to idle for 30f before swapping out
                                navi_animation:set_state("CHARACTER_IDLE")
                                navi_animation:set_playback(Playback.Loop)
                                ChipNaviLib.delay(30, function()
                                    -- play the appear jingle as the navi swaps back out
                                    Resources.play_audio(APPEAR_SFX, AudioBehavior.Default)
                                    ChipNaviLib.swap_in(user, navi, function()
                                        action:end_action()
                                    end)
                                end)
                            end)
                        end)
                    end)
                    end)
                end)
            end)
                end)
            end)
        end)

        Field.spawn(navi, spawn_tile)
    end

    action.on_action_end_func = function()
        if previously_visible ~= nil then
            user:sprite():set_visible(previously_visible)
        end

        if navi and not navi:deleted() then
            navi:erase()
        end
    end

    return action
end
