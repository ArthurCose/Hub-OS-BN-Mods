---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
local character_animation = "battle.animation"
local scan_sfx = Resources.load_audio("scan.ogg")
local shock_sfx = Resources.load_audio("shock.ogg")
local laser_texture = Resources.load_texture("laser.png")
local scan_texture = Resources.load_texture("dot.png")
local CHARACTER_TEXTURE = Resources.load_texture("battle.grayscale.png")

function character_init(self, character_info)
    -- Required function, main package information
    -- Load character resources
    local base_animation_path = character_animation
    self:set_texture(CHARACTER_TEXTURE, true)
    self.animation = self:animation()
    self.animation:load(base_animation_path)
    -- self.animation:set_playback_speed(anim_speed)
    -- Load extra resources
    -- Set up character meta
    self:set_name(character_info.name)
    self:set_health(character_info.hp)
    self:set_height(40)
    self.damage = (character_info.damage)
    self:set_element(Element.Elec)
    self:enable_sharing_tile(false)
    -- self:set_explosion_behavior(4, 1, false)
    self:set_offset(0 * 0.5, 0 * 0.5)
    self:set_palette(Resources.load_texture(character_info.palette))
    self.frames_between_actions = 60
    self.steps = 8
    self.max_laser_duration = 118
    self.laser_duration = self.max_laser_duration - 1
    self.laserspells = {}
    self.started = false
    self.state = "attacking"
    self.look_direction = "downtoup"
    self:add_aux_prop(StandardEnemyAux.new())
    self.next_look_anim = nil
    self.animation:set_state("SPAWN")

    -- Initial state

    self.choose_next_direction = function(self)
        if is_forward_direction(self.current_direction) then
            local currentY = self:get_tile():y()
            if currentY == 3 then
                --if bottom row, don't look down
                self.current_direction = Direction.join(self:facing(), Direction.Up)
                self.next_look_anim = "LOOK_UP"
                return
            elseif currentY == 1 then
                --it top row, don't look up
                self.current_direction = Direction.join(self:facing(), Direction.Down)
                self.next_look_anim = "LOOK_DOWN"
                return
            end
            if self.look_direction == "downtoup" then
                self.current_direction = Direction.join(self:facing(), Direction.Up)
                self.next_look_anim = "LOOK_UP"
            elseif self.look_direction == "uptodown" then
                self.current_direction = Direction.join(self:facing(), Direction.Down)
                self.next_look_anim = "LOOK_DOWN"
            end
        elseif is_up_direction(self.current_direction) then
            self.current_direction = self:facing()
            self.look_direction = "uptodown"
            self.next_look_anim = "LOOK_FORWARD_FROM_UP"
        elseif is_down_direction(self.current_direction)
        then
            self.next_look_anim = "LOOK_FORWARD_FROM_DOWN"
            self.current_direction = self:facing()
            self.look_direction = "downtoup"
        end
    end

    local despawn_lasers = function()
        for index, laser in ipairs(self.laserspells) do
            laser:erase()
            self.laserspells[index] = nil
        end
    end

    self.on_update_func = function(self)
        if not self.started then
            self.animation:set_state("IDLE_FORWARD")
            self.current_direction = self:facing()
            self.started = true
        end
        self.laser_duration = self.laser_duration + 1
        if self.state == "attacking" and self.laser_duration == self.max_laser_duration then
            despawn_lasers()
            self.state = "idle"
            self.animation:set_state(get_idle_anim(self))
            self:choose_next_direction()
            self.animation:on_complete(function()
                self.animation:set_state(self.next_look_anim)
                create_scanner(self)
                self.state = "scan"
            end)
        end
    end

    --despawn laser and scanners on deleted.
    self:on_delete(function(self)
        despawn_lasers()
    end)
end

function create_scanner(owner)
    local team = owner:team()
    local direction = owner.current_direction
    local max_scans = 9

    local spell = Spell.new(team)
    spell:set_facing(owner:facing())
    spell:sprite():set_layer(-1)
    spell:set_hit_props(
        HitProps.new(
            0,
            Hit.Drain,
            Element.None,
            owner:context(),
            Drag.new()
        )
    )

    local sprite = spell:sprite()
    sprite:set_texture(scan_texture)
    spell:set_offset(0, -10)

    local animation = spell:animation()
    animation:load("dot.animation")
    animation:set_state("0")
    animation:set_playback(Playback.Loop)
    animation:apply(sprite)

    local next_tile = owner:get_tile(direction, 1)
    local start_tile = owner:get_tile(direction, 1)
    local wait_frames = 0
    local scans = 0

    spell.on_update_func = function()
        if next_tile == nil or next_tile:is_edge() then
            next_tile = start_tile
            return
        end
        if scans > max_scans or owner:deleted() then
            spell:erase()
            skip_turn(owner)
        end
        wait_frames = wait_frames + 1
        if wait_frames == 8 then
            spell:teleport(next_tile)
            scans = scans + 1
            Resources.play_audio(scan_sfx, AudioBehavior.NoOverlap)
            next_tile = next_tile:get_tile(direction, 1)
            wait_frames = 0
        end
        spell:attack_tile()
    end

    spell.on_collision_func = function(self, other)
        if Character.from(other) then
            spell:erase()
            action_shock(owner)
            owner.wait_time = 0
        end
    end

    Field.spawn(spell, next_tile)
end

function get_attack_anim(char)
    if is_forward_direction(char.current_direction) then
        return "ATTACK_FORWARD"
    elseif is_up_direction(char.current_direction) then
        return "ATTACK_UP"
    else
        return "ATTACK_DOWN"
    end
end

function get_idle_anim(char)
    if is_forward_direction(char.current_direction) then
        return "IDLE_FORWARD"
    elseif is_up_direction(char.current_direction) then
        return "IDLE_UP"
    elseif is_down_direction(char.current_direction) then
        return "IDLE_DOWN"
    end
end

function skip_turn(character)
    -- sensor did not detect enemies, act as if character attacked so we can go into idle animation
    character.state = "attacking"
    character.laser_duration = character.max_laser_duration - 1
end

function action_shock(character)
    --begin the attack animation for laser
    character.state = "attacking"
    local attackAnim = get_attack_anim(character)
    local shock_anim = character.animation
    shock_anim:set_state(attackAnim)
    shock_anim:on_frame(1, function()
        character:set_counterable(true)
        Resources.play_audio(shock_sfx, AudioBehavior.Default)
    end)

    shock_anim:on_frame(5, function()
        spawn_laser(character)
        character.laser_duration = 0
    end)
    shock_anim:on_frame(6, function()
        character:set_counterable(false)
        character.steps = 0
        --character.animation:set_playback(Playback.Loop)
        character.state = "attacking"
    end)
end

function spawn_laser(owner)
    --spawn paralyzing laser for owner
    local team = owner:team()
    local direction = owner.current_direction
    local tile = owner:get_tile(direction, 1)
    local laser_hit_props = HitProps.new(
        owner.damage,
        Hit.Paralyze | Hit.Flinch | Hit.PierceInvis | Hit.PierceGuard,
        Element.Elec,
        owner:context(),
        Drag.new()
    )
    local spawn_next
    spawn_next = function()
        if tile == nil or tile:is_edge() then return end

        local spell = Spell.new(team)
        spell:set_facing(owner:facing())
        spell:set_hit_props(laser_hit_props)

        local sprite = spell:sprite()
        sprite:set_texture(laser_texture)
        spell:set_offset(0, -25)

        local animation = spell:animation()
        animation:load("laser.animation")

        if is_up_direction(direction) then
            animation:set_state("DIAGONAL_1")
        elseif (is_down_direction(direction)) then
            animation:set_state("DIAGONAL_2")
        else
            animation:set_state("Straight")
        end

        animation:set_playback(Playback.Loop)
        animation:apply(sprite)

        animation:on_frame(2, function()
            tile = spell:get_tile(direction, 1)
        end)
        animation:on_frame(4, function()
            spawn_next()
        end, true)

        spell.on_update_func = function()
            if owner:deleted() then
                spell:delete()
            else
                spell:attack_tile()
            end
        end

        spell.on_attack_func = function(_, other)
            local particle = bn_assets.HitParticle.new("ELEC")
            particle:set_offset(0, -other:height() // 2)
            Field.spawn(particle, spell:current_tile())
        end

        table.insert(owner.laserspells, spell)
        Field.spawn(spell, tile)
    end
    spawn_next()
end

--
function is_forward_direction(dir)
    -- check if direction is forward
    return dir == Direction.Left or dir == Direction.Right
end

function is_up_direction(dir)
    -- check if direction contains up
    return dir == Direction.UpLeft or dir == Direction.UpRight
end

function is_down_direction(dir)
    -- check if direction contains down
    return dir == Direction.DownLeft or dir == Direction.DownRight
end

return character_init
