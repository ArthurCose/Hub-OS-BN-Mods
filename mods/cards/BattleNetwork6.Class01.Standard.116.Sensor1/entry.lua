-- BN6 Standard 116 - Sensor1
-- Based somewhat on BN3 KillerEye encounter
-- The Sensors are Type 1 Obstacles
-- Sensors can spawn on holes

---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local APPEAR_SFX = bn_assets.load_audio("appear.ogg")
local TIME_LIMIT = 1500 -- length of time the Sensor should stay (in frames)

local SENSOR_TEXTURE = Resources.load_texture("battle.png")
local SENSOR_COLOR   = Resources.load_texture("palette.png")
local SENSOR_ANIM    = _folder_path .. "battle.animation" -- modified from Virus encounter
local SENSOR_HEIGHT  = 40

--local LASER_TEXTURE = Resources.load_texture("erase_beam.png")
--local LASER_ANIM    = bn_assets.fetch_animation_path("erase_beam.animation")
-- Fetching these locally as opposed to using BN Assets
-- in order to prevent perspective flipping issue with offsets
local LASER_TEXTURE = Resources.load_texture("erase_beam.png")
local LASER_ANIM    = "erase_beam.animation"
--local LASER_AUDIO   = Resources.load_audio("shock.ogg")
--local LASER_AUDIO   = bn_assets.load_audio("eraseman_beam.ogg")
local LASER_AUDIO   = bn_assets.load_audio("shock.ogg")

--local SCAN_TEXTURE  = bn_assets.load_texture("erase_beam_dot.png")
--local SCAN_ANIM     = bn_assets.fetch_animation_path("erase_beam_dot.animation")
local SCAN_TEXTURE  = Resources.load_texture("erase_beam_dot.png")
local SCAN_ANIM     = "erase_beam_dot.animation"
local SCAN_AUDIO    = Resources.load_audio("scan.ogg")
--local SCAN_AUDIO    = bn_assets.load_audio("magnum_cursor.ogg")



function is_forward_direction(dir)
    return dir == Direction.Left or dir == Direction.Right
end

function is_up_direction(dir)
    return dir == Direction.UpLeft or dir == Direction.UpRight
end

function is_down_direction(dir)
    return dir == Direction.DownLeft or dir == Direction.DownRight
end


-- In these functions, the owner is the sensor
function spawn_laser(owner, facing_dir, laser_props)
    local team = owner:team()
    local tile = owner:get_tile(direction, 1)

    local spawn_next
    spawn_next = function()
        if tile == nil or tile:is_edge() then return end

        local spell = Spell.new(team)
        spell:set_facing(owner:facing())
        spell:set_hit_props(
            HitProps.from_card(
                laser_props,
                owner:context()
            )
        )

        local sprite = spell:sprite()
        sprite:set_texture(LASER_TEXTURE)

        local animation = spell:animation()
        animation:load(LASER_ANIM)

        if     is_up_direction(facing_dir)   then animation:set_state("UP")
        elseif is_down_direction(facing_dir) then animation:set_state("DOWN")
        else animation:set_state("FORWARD") end

        animation:set_playback(Playback.Loop)
        animation:apply(sprite)

        animation:on_frame(2, function()
            tile = spell:get_tile(facing_dir, 1)
        end)
        animation:on_frame(4, function()
            spawn_next()
        end, true)

        local spell_timer = 130 -- according to N1GP
        local cooldown  = -1
        local re_attack = true
        spell.on_update_func = function()
            if spell_timer <= 0 then spell:delete() end
            spell_timer = spell_timer - 1

            -- Simulating lingering hitbox
            cooldown = cooldown - 1
            if owner:deleted() then spell:delete()
            elseif re_attack then 
                spell:attack_tile() 
                cooldown  = 2 -- docs state attack_tile must pause for 2f
            end

            if cooldown <= -1 and (not spell:current_tile():is_reserved()) then re_attack = true end
        end

        spell.on_attack_func = function(_, other)
            local particle = bn_assets.HitParticle.new("ELEC")
            particle:set_offset(0, -other:height() // 2)
            Field.spawn(particle, spell:current_tile())
            re_attack = false
        end

        Field.spawn(spell, tile)
    end

    spawn_next()
end


function get_attack_anim(dir_string)
    if dir_string == "IDLE_FORWARD" then
        return "ATTACK_FORWARD"
    elseif dir_string == "IDLE_UP" then
        return "ATTACK_UP"
    else
        return "ATTACK_DOWN"
    end
end


function action_shock(character, facing_dir, laser_props, dir_to_face)
    local attack_anim = get_attack_anim(dir_to_face)
    local shock_anim = character:animation()
    local pre_shock_anim_state = shock_anim:state()
    shock_anim:set_state(attack_anim)
    shock_anim:set_playback(Playback.Once)

    shock_anim:on_frame(1, function()
        Resources.play_audio(LASER_AUDIO, AudioBehavior.NoOverlap)
    end)
    shock_anim:on_frame(5, function()
        spawn_laser(character, facing_dir, laser_props)
    end)

    shock_anim:on_complete(function()
        character:delete()
        -- shock_anim:set_state(pre_shock_anim_state)
        -- shock_anim:set_playback(Playback.Loop)
        -- local cooldown = character:create_component(Lifetime.ActiveBattle)
        -- local cooldown_timer = 20 -- before scanning again
        -- cooldown.on_update_func = function(self)
        --     if cooldown_timer <= 0 then 
        --         create_scanner(character, facing_dir, laser_props, dir_to_face)
        --         self:eject()
        --     end
        --     cooldown_timer = cooldown_timer - 1
        -- end
    end)
end


function create_scanner(owner, facing_dir, laser_props, dir_to_face)
    local team = owner:team()

    -- The scanning reticles are a non-damaging spell
    local spell = Spell.new(team)
    spell:set_facing(owner:facing())
    spell:sprite():set_layer(-1)
    spell:set_hit_props(
        HitProps.new( -- Props to properly detect flashing/guarding enemies
            0,
            Hit.Drain | Hit.PierceGuard | Hit.PierceInvis | Hit.RetainIntangible, 
            Element.None,
            owner:context(),
            Drag.new()
        )
    )

    local sprite = spell:sprite()
    sprite:set_texture(SCAN_TEXTURE)

    local animation = spell:animation()
    animation:load(SCAN_ANIM)
    animation:set_state("DEFAULT")
    animation:set_playback(Playback.Loop)
    animation:apply(sprite)

    local next_tile  = owner:get_tile(facing_dir, 1)
    local start_tile = owner:get_tile(facing_dir, 1)
    local wait_frames = 0

    spell.on_update_func = function()
        if next_tile == nil or next_tile:is_edge() then
            next_tile = start_tile
            return
        end
        if owner:deleted() then spell:erase() end
        wait_frames = wait_frames + 1
        if wait_frames == 8 then
            spell:teleport(next_tile)
            Resources.play_audio(SCAN_AUDIO, AudioBehavior.NoOverlap)
            next_tile = next_tile:get_tile(facing_dir, 1)
            wait_frames = 0
        end
        spell:attack_tile()
    end

    local spell_cooldown = 0
    local attacking = false
    spell.on_collision_func = function(self, other)
        if Character.from(other) and spell_cooldown <= 0 then
            self:erase()
            --spell_cooldown = 14
            if not attacking then
                action_shock(owner, facing_dir, laser_props, dir_to_face)
                attacking = true
            end
        end
        --spell_cooldown = spell_cooldown - 1
    end

    Field.spawn(spell, next_tile)
end


function spawn_sensor(user, props, tile)
    if tile:is_reserved() then return end
    Resources.play_audio(APPEAR_SFX)

    -- Determining the direction the Sensor should face
    local dir_to_face  = "IDLE_FORWARD" -- anim, default
    local facing_dir   = user:facing() -- actual direction, default
    local field_height = Field.height() - 2
    if tile:y() == 1 then -- top-most row
        dir_to_face = "IDLE_DOWN"
        facing_dir = Direction.join(facing_dir, Direction.Down)
    elseif tile:y() == field_height then -- bottom-most row
        dir_to_face = "IDLE_UP"
        facing_dir = Direction.join(facing_dir, Direction.Up)
    end

    -- Spawning the sensor, assigning values
    local sensor = Obstacle.new(user:team())
    sensor:set_owner(user)
    sensor:set_facing(user:facing())
    sensor:set_health(20) -- BN6 value
    sensor:set_height(SENSOR_HEIGHT)
    sensor:set_texture(SENSOR_TEXTURE)
    sensor:set_palette(SENSOR_COLOR)

    local sensor_anim  = sensor:animation()
    local sensor_ready = false
    sensor_anim:load(SENSOR_ANIM)
    sensor_anim:set_state("SLEEP")
    sensor_anim:on_complete(function()
        sensor_anim:set_state("WAKE")
        sensor_anim:on_complete(function()
            sensor_ready = true
            sensor_anim:set_state(dir_to_face)
            sensor_anim:set_playback(Playback.Loop)
        end)
    end)
    sensor_anim:pause() -- Pausing due to spawning in time-freeze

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
    local sensor_startup = 14  -- according to N1GP
    local scan_begun = false
    sensor.on_update_func = function()
        if TurnGauge.frozen() then return end
        sensor_anim:resume()
        --sensor_anim:update()

        -- Will only create the scanner once from here after cooldown is over
        if sensor_ready and not scan_begun then
            sensor_startup = sensor_startup - 1
            if sensor_startup <= 0 then
                scan_begun = true
                create_scanner(sensor, facing_dir, props, dir_to_face)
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
function card_init(user, props)
    local action = Action.new(user)
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
        local tile = user:get_tile(user:facing(), 1)
        if not tile then return end

        local artifact = bn_assets.MobMove.new("MEDIUM_START")
        artifact:set_offset(0, -SENSOR_HEIGHT // 2)

        artifact.on_spawn_func = function()
            spawn_sensor(user, props, tile)
        end

        Field.spawn(artifact, tile)
    end

    return action
end
