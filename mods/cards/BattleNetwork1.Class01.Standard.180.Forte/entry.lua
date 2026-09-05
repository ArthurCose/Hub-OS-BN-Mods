---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("bass_chip_bn1.png")
local NAVI_ANIM_PATH = _folder_path .. "bass_chip_bn1.animation"

local FIRE_TEXTURE = Resources.load_texture("bass_fire.png")
local FIRE_ANIM_PATH = _folder_path .. "bass_fire.animation"

local shadow = bn_assets.load_texture("navi_shadow.png")

local CHARGE_AUDIO = Resources.load_audio("bass_charge.ogg")
local APPEAR_AUDIO = Resources.load_audio("appear.ogg")
local SHOT_AUDIO = Resources.load_audio("AirBurst.ogg")

-- timing (frames @ 60fps)
local IDLE_FRAMES = 60
local CHARGE_LOOP_FRAMES = 60 -- 1.5s
local FIRE_INTERVAL = 8       -- frames between bullets
local BULLET_COUNT = 18
local POST_FIRE_WAIT = 45     -- let the last bullets finish before swapping out
local TRAVEL_STEP = 8         -- frames a flame stays on its tile before vanishing
local LINE_OVERLAP = 3        -- ignite the next tile this many frames early, so the
                             -- overlapping flames read as a continuous line of fire
local FIRE_PIXELS_UP = 10      -- draw the flame this many pixels above the floor
local SHAKE_STRENGTH = 3     -- screen-shake pixels per shot (slight)
local SHAKE_DURATION = 3    -- screen-shake length in frames per shot

---@param user Entity
---@param props CardProperties
function card_init(user, props)
    local action = Action.new(user)
    action:set_lockout(ActionLockout.new_sequence())
    action:create_step()

    local previously_visible
    local navi ---@type Entity
    local navi_animation ---@type Animation

    -- forward-declared so each flame can ignite the next tile
    local spawn_fire

    -- one flame on a single tile: plays FIRE once (no loop), hits its tile once,
    -- and quickly ignites the next tile so the discharge races across the floor
    ---@param facing Direction
    ---@param hit_props HitProps
    ---@param start_offset number? frames to skip into the FIRE anim (travel head-start)
    spawn_fire = function(facing, hit_props, start_offset)
        local spell = Spell.new(user:team())
        spell:set_facing(facing)
        spell:set_texture(FIRE_TEXTURE)

        local spell_anim = spell:animation()
        spell_anim:load(FIRE_ANIM_PATH)
        spell_anim:set_state("FIRE")
        spell_anim:set_playback(Playback.Once)
        -- when the flame travels onto a new tile, resume the animation where the
        -- previous tile's flame left off, so FIRE plays through once (not restart)
        if start_offset and start_offset > 0 then
            spell_anim:sync_time(start_offset)
        end
        -- play once, no loop; the flame is gone once its animation finishes
        spell_anim:on_complete(function() spell:erase() end)

        spell:set_hit_props(hit_props)

        local hit_done = false
        local spawned_next = false
        local handed_off = false
        local offset_done = false
        local elapsed = 0

        -- piercing: the flame passes THROUGH whatever it hits (does not stop),
        -- it just bursts a bass_fire "HIT" effect at a random spot on the target
        spell.on_collision_func = function(self, other)
            local t = (other and other:current_tile()) or self:current_tile()
            if t then
                local burst = Artifact.new()
                burst:set_texture(FIRE_TEXTURE)
                local burst_anim = burst:animation()
                burst_anim:load(FIRE_ANIM_PATH)
                burst_anim:set_state("HIT")
                burst_anim:on_complete(function() burst:erase() end)
                burst:sprite():set_scale(1.2, 1.2)
                burst:set_offset(math.random(-14, 14), math.random(-30, -4))
                Field.spawn(burst, t)
            end
        end

        spell.on_update_func = function(self)
            -- keep the current tile highlighted while the flame sits on it
            -- (highlights reset each frame, so re-apply every update)
            local cur = self:current_tile()
            if cur then
                cur:set_highlight(Highlight.Solid)

                -- lift the flame sprite up off the floor by FIRE_PIXELS_UP pixels
                if not offset_done then
                    offset_done = true
                    self:set_offset(0, -FIRE_PIXELS_UP)
                end
            end

            -- damage this tile exactly once
            if not hit_done then
                hit_done = true
                self:attack_tile()
            end

            elapsed = elapsed + 1

            -- ignite the next tile LINE_OVERLAP frames before this flame vanishes,
            -- so neighboring tiles overlap briefly and read as a line of fire.
            -- carry the animation time forward so FIRE plays through once (no restart).
            if not spawned_next and elapsed >= (TRAVEL_STEP - LINE_OVERLAP) then
                spawned_next = true

                local nxt = self:get_tile(facing, 1)
                if nxt and not nxt:is_edge()
                    and nxt:state() ~= TileState.Broken
                    and nxt:state() ~= TileState.PermaHole then
                    Field.spawn(spawn_fire(facing, hit_props, (start_offset or 0) + elapsed), nxt)
                    handed_off = true
                end
            end

            -- vanish after the full step (leaving the overlap window above). The
            -- last flame at the edge never handed off, so it plays out its anim.
            if handed_off and elapsed >= TRAVEL_STEP then
                self:erase()
            end
        end

        return spell
    end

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

        -- ---- phase 4: fire 18 bullets in volleys of 3 distinct random rows ----
        local function begin_firing()
            navi_animation:set_state("CHARACTER_SHOOT_START")
            navi_animation:set_playback(Playback.Once)
            navi_animation:on_complete(function()
                navi_animation:set_state("CHARACTER_SHOOT_LOOP")
                navi_animation:set_playback(Playback.Loop)

                local facing = navi:facing()

                -- column directly in front of Bass
                local front = navi:get_tile(facing, 1)
                local fx = front and front:x() or navi:current_tile():x()

                -- playable rows in that column (exclude edges)
                local rows = {}
                for y = 0, Field.height() - 1 do
                    local t = Field.tile_at(fx, y)
                    if t and not t:is_edge() then
                        rows[#rows + 1] = y
                    end
                end

                -- even distribution: draw from a shuffled bag of all rows that
                -- refills once empty, so every row is used equally (no clustering)
                local bag = {}
                local function next_row()
                    if #rows == 0 then return nil end
                    if #bag == 0 then
                        for i = 1, #rows do bag[i] = rows[i] end
                        -- shuffle (Fisher-Yates) so the order within a cycle varies
                        for i = #bag, 2, -1 do
                            local j = math.random(1, i)
                            bag[i], bag[j] = bag[j], bag[i]
                        end
                    end
                    return table.remove(bag)
                end

                local fired = 0
                local timer = 0
                local wait = 0

                local fire_comp = navi:create_component(Lifetime.Scene)
                fire_comp.on_update_func = function()
                    if fired < BULLET_COUNT then
                        if timer <= 0 then
                            timer = FIRE_INTERVAL
                            local y = next_row()
                            if y then
                                local start_tile = Field.tile_at(fx, y)
                                if start_tile then
                                    local hit_props = HitProps.from_card(props, user:context())
                                    Field.spawn(spawn_fire(facing, hit_props), start_tile)
                                    Resources.play_audio(SHOT_AUDIO, AudioBehavior.Default)
                                    Field.shake(SHAKE_STRENGTH, SHAKE_DURATION)
                                end
                            end
                            fired = fired + 1
                        end
                        timer = timer - 1
                        return
                    end

                    -- all fired: return to idle, let the last chains travel, then swap out
                    if wait == 0 then
                        navi_animation:set_state("CHARACTER_IDLE")
                        navi_animation:set_playback(Playback.Loop)
                    end
                    wait = wait + 1
                    if wait < POST_FIRE_WAIT then return end
                    fire_comp:eject()

                    -- ---- swap Bass out, bring the user back ----
                    navi_animation:set_state("CHARACTER_MOVE")
                    navi_animation:set_playback(Playback.Once)
                    Resources.play_audio(APPEAR_AUDIO, AudioBehavior.Default)
                    navi_animation:on_complete(function()
                        navi:hide()
                        ChipNaviLib.delay_for_swap(function()
                            ChipNaviLib.enter(user, function()
                                action:end_action()
                            end)
                        end)
                    end)
                end
            end)
        end

        -- ---- phase 3: charge start -> charge loop for 1.5s ----
        local function begin_charge()
            navi_animation:set_state("CHARACTER_CHARGE_START")
            navi_animation:set_playback(Playback.Once)
            navi_animation:on_complete(function()
                navi_animation:set_state("CHARACTER_CHARGE_LOOP")
                navi_animation:set_playback(Playback.Loop)
                Resources.play_audio(CHARGE_AUDIO, AudioBehavior.Default)

                local elapsed = 0
                local comp = navi:create_component(Lifetime.Scene)
                comp.on_update_func = function()
                    elapsed = elapsed + 1
                    if elapsed < CHARGE_LOOP_FRAMES then return end
                    comp:eject()
                    begin_firing()
                end
            end)
        end

        -- ---- phase 2: idle for 40f ----
        local function begin_idle()
            navi_animation:set_state("CHARACTER_IDLE")
            navi_animation:set_playback(Playback.Loop)

            local elapsed = 0
            local comp = navi:create_component(Lifetime.Scene)
            comp.on_update_func = function()
                elapsed = elapsed + 1
                if elapsed < IDLE_FRAMES then return end
                comp:eject()
                begin_charge()
            end
        end

        -- ---- phase 1: swap the user out, Bass in via CHARACTER_MOVE ----
        -- Bass's CHARACTER_MOVE is a single frame, so drive it manually instead
        -- of ChipNaviLib.enter (which applies a 4-frame override).
        ChipNaviLib.exit(user, function()
            ChipNaviLib.delay_for_swap(function()
                navi:reveal()
                navi_animation:set_state("CHARACTER_MOVE")
                navi_animation:set_playback(Playback.Once)
                Resources.play_audio(APPEAR_AUDIO, AudioBehavior.Default)
                navi_animation:on_complete(begin_idle)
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
