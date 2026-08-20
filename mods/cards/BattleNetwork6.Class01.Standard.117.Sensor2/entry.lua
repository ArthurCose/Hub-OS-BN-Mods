-- BN6 Standard 116 - Sensor1
-- Based somewhat on BN3 KillerEye encounter
-- The Sensors are Type 1 Obstacles
-- Sensors can spawn on holes

---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local APPEAR_SFX = bn_assets.load_audio("appear.ogg")
local TIME_LIMIT = 1500 -- length of time the Sensor should stay (in frames)

local SENSOR_TEXTURE = Resources.load_texture("battle.png")
local SENSOR_COLOR = Resources.load_texture("palette.png")
local SENSOR_ANIM = _folder_path .. "battle.animation" -- modified from Virus encounter
local SENSOR_HEIGHT = 40

--local LASER_TEXTURE = Resources.load_texture("erase_beam.png")
--local LASER_ANIM  = bn_assets.fetch_animation_path("erase_beam.animation")
-- Fetching these locally as opposed to using BN Assets
-- in order to prevent perspective flipping issue with offsets
local LASER_TEXTURE = bn_assets.load_texture("erase_beam.png")
local LASER_ANIM = bn_assets.fetch_animation_path("erase_beam.animation")
local LASER_AUDIO = bn_assets.load_audio("shock.ogg")

local SCAN_TEXTURE = bn_assets.load_texture("erase_beam_dot.png")
local SCAN_ANIM = bn_assets.fetch_animation_path("erase_beam_dot.animation")
local SCAN_AUDIO = Resources.load_audio("scan.ogg")
--local SCAN_AUDIO = bn_assets.load_audio("magnum_cursor.ogg")


---@param team Team
---@param tile Tile
local function contains_hittable(team, tile)
    local hittable = false

    tile:find_characters(function(e)
        if e:hittable() and not e:is_team(team) then
            hittable = true
        end
        return false
    end)

    if hittable then
        return true
    end

    tile:find_obstacles(function(e)
        if e:hittable() and not e:is_team(team) then
            hittable = true
        end
        return false
    end)

    if hittable then
        return true
    end

    return false
end

---@param sensor Entity
---@param scan_dir Direction
---@param hit_props HitProps
local function spawn_laser(sensor, scan_dir, hit_props)
    local team = sensor:team()
    local facing = sensor:facing()
    local prev_tile = sensor:current_tile()

    local function spawn_next()
        local tile = prev_tile:get_tile(scan_dir, 1)

        if not tile or tile:is_edge() then
            return
        end

        prev_tile = tile

        local spell = Spell.new(team)
        spell:set_facing(facing)
        spell:set_hit_props(hit_props)
        spell:set_elevation(24)

        local sprite = spell:sprite()
        sprite:set_texture(LASER_TEXTURE)

        local animation = spell:animation()
        animation:load(LASER_ANIM)

        local _, y_dir = Direction.split(scan_dir)
        if y_dir == Direction.Up then
            animation:set_state("UP")
        elseif y_dir == Direction.Down then
            animation:set_state("DOWN")
        else
            animation:set_state("FORWARD")
        end

        animation:set_playback(Playback.Loop)

        animation:on_frame(4, function()
            spawn_next()
        end, true)

        local spell_timer = 130 -- according to N1GP
        spell.on_update_func = function()
            if spell_timer <= 0 then spell:delete() end
            spell_timer = spell_timer - 1

            if sensor:deleted() then
                spell:delete()
                return
            end

            if contains_hittable(spell:team(), spell:current_tile()) then
                spell:attack_tile()
            end
        end

        spell.on_attack_func = function(_, other)
            local particle = bn_assets.HitParticle.new("ELEC")
            particle:set_offset(0, -other:height() // 2)
            Field.spawn(particle, spell:current_tile())
        end

        Field.spawn(spell, tile)
    end

    spawn_next()
end

---@param scan_dir Direction
local function get_attack_anim(scan_dir)
    local _, y_dir = Direction.split(scan_dir)

    if y_dir == Direction.Up then
        return "ATTACK_UP"
    elseif y_dir == Direction.Down then
        return "ATTACK_DOWN"
    else
        return "ATTACK_FORWARD"
    end
end

---@param sensor Entity
---@param scan_dir Direction
---@param hit_props HitProps
local function action_shock(sensor, scan_dir, hit_props)
    local attack_anim = get_attack_anim(scan_dir)
    local shock_anim = sensor:animation()
    -- local pre_shock_anim_state = shock_anim:state()
    shock_anim:set_state(attack_anim)
    shock_anim:set_playback(Playback.Once)

    shock_anim:on_frame(1, function()
        Resources.play_audio(LASER_AUDIO, AudioBehavior.NoOverlap)
    end)
    shock_anim:on_frame(5, function()
        spawn_laser(sensor, scan_dir, hit_props)
    end)

    shock_anim:on_complete(function()
        sensor:delete()
        -- shock_anim:set_state(pre_shock_anim_state)
        -- shock_anim:set_playback(Playback.Loop)
        -- local cooldown = character:create_component(Lifetime.ActiveBattle)
        -- local cooldown_timer = 20 -- before scanning again
        -- cooldown.on_update_func = function(self)
        --     if cooldown_timer <= 0 then
        --         create_scanner(character, scan_dir, hit_props)
        --         self:eject()
        --     end
        --     cooldown_timer = cooldown_timer - 1
        -- end
    end)
end

---@param sensor Entity
---@param scan_dir Direction
---@param hit_props HitProps
local function create_scanner(sensor, scan_dir, hit_props)
    local team = sensor:team()
    local facing = sensor:facing()

    local start_tile = sensor:get_tile(scan_dir, 1)

    if not start_tile then
        return
    end

    -- The scanning reticles are a non-damaging spell
    local spell = Spell.new(team)
    spell:set_facing(facing)
    spell:sprite():set_layer(-1)
    spell:set_hit_props(
        HitProps.new( -- Props to properly detect flashing/guarding enemies
            0,
            Hit.Drain | Hit.PierceInvis | Hit.RetainIntangible,
            Element.None,
            sensor:context()
        )
    )

    local sprite = spell:sprite()
    sprite:set_texture(SCAN_TEXTURE)

    local animation = spell:animation()
    animation:load(SCAN_ANIM)
    animation:set_state("DEFAULT")
    animation:set_playback(Playback.Loop)

    ---@type Tile?
    local next_tile = start_tile
    local wait_frames = 0

    spell.on_update_func = function()
        if not next_tile or next_tile:is_edge() then
            next_tile = start_tile
            return
        end

        if sensor:deleted() then
            spell:erase()
            return
        end

        wait_frames = wait_frames + 1

        if wait_frames == 8 then
            spell:teleport(next_tile)
            Resources.play_audio(SCAN_AUDIO, AudioBehavior.NoOverlap)
            next_tile = next_tile:get_tile(scan_dir, 1)
            wait_frames = 0
        end

        spell:attack_tile()
    end

    local spell_cooldown = 0
    local attacking = false
    spell.on_collision_func = function(_, other)
        if Character.from(other) and spell_cooldown <= 0 then
            spell:erase()
            --spell_cooldown = 14
            if not attacking then
                action_shock(sensor, scan_dir, hit_props)
                attacking = true
            end
        end
        --spell_cooldown = spell_cooldown - 1
    end

    Field.spawn(spell, start_tile)
end

---@param user Entity
---@param hit_props HitProps
---@param tile Tile
local function spawn_sensor(user, hit_props, tile)
    if tile:is_reserved() then return end

    Resources.play_audio(APPEAR_SFX)

    -- Determining the direction the Sensor should face
    local scan_state = "IDLE_FORWARD" -- anim, default
    local scan_dir = user:facing()    -- actual direction, default
    local field_height = Field.height()
    if tile:y() < field_height // 2 then
        -- above center
        scan_state = "IDLE_DOWN"
        scan_dir = Direction.join(scan_dir, Direction.Down)
    elseif tile:y() > field_height // 2 then
        -- below center
        scan_state = "IDLE_UP"
        scan_dir = Direction.join(scan_dir, Direction.Up)
    end

    -- Spawning the sensor, assigning values
    local sensor = Obstacle.new(user:team())
    sensor:set_owner(user)
    sensor:set_facing(user:facing())
    sensor:set_health(20) -- BN6 value
    sensor:set_height(SENSOR_HEIGHT)
    sensor:set_texture(SENSOR_TEXTURE)
    sensor:set_palette(SENSOR_COLOR)
    sensor:set_frozen(TurnGauge.frozen())

    local sensor_anim  = sensor:animation()
    local sensor_ready = false
    sensor_anim:load(SENSOR_ANIM)
    sensor_anim:set_state("SLEEP")
    sensor_anim:on_complete(function()
        sensor_anim:set_state("WAKE")
        sensor_anim:on_complete(function()
            sensor_ready = true
            sensor_anim:set_state(scan_state)
            sensor_anim:set_playback(Playback.Loop)
        end)
    end)

    -- For instantly deleting the Sensor when hit by PierceGuard/Break
    local break_defense = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
    break_defense.defense_func = function(defense, _, defender, hit_props)
        local break_hit = hit_props.element == Element.Break
            or hit_props.secondary_element == Element.Break
            or hit_props.flags & Hit.PierceGuard ~= 0
        if break_hit and not defense:damage_blocked() then defender:delete() end
    end
    sensor:add_defense_rule(break_defense)

    -- Time limit and attack routine
    local time = 0
    local sensor_startup = 14 -- according to N1GP
    local scan_begun = false
    sensor.on_update_func = function()
        -- Will only create the scanner once from here after cooldown is over
        if sensor_ready and not scan_begun then
            sensor_startup = sensor_startup - 1
            if sensor_startup <= 0 then
                scan_begun = true
                create_scanner(sensor, scan_dir, hit_props)
            end
        end

        time = time + 1
        if time >= TIME_LIMIT then
            sensor:delete()
            return
        end
    end

    sensor.on_delete_func = function()
        Field.spawn(Explosion.new(), sensor:current_tile())
        sensor:erase()
    end

    Field.spawn(sensor, tile)
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
    local action = Action.new(user)
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
        local tile = user:get_tile(user:facing(), 1)

        if not tile then return end

        local hit_props = HitProps.from_card(props, user:context())

        local artifact = bn_assets.MobMove.new("MEDIUM_START")
        artifact:set_offset(0, -SENSOR_HEIGHT // 2)

        artifact.on_spawn_func = function()
            spawn_sensor(user, hit_props, tile)
        end

        Field.spawn(artifact, tile)
    end

    return action
end
