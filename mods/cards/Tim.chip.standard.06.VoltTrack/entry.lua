local bn_helpers = require("BattleNetwork.Assets")
local battle_helpers = require("Battle.Helpers")

local THUNDER_TEXTURE = (_folder_path .."blue_lightning.png")
local THUNDER_ANIM = (_folder_path .."blue_lightning.animation")
local THUNDER_SFX = bn_helpers.load_audio("elementman_thunder.ogg")
local ELEC_CUSTOM_TEXTURE = (_folder_path .. "blue_lightning_hit_eff.png")
local ELEC_CUSTOM_ANIM = (_folder_path .. "blue_lightning_hit_eff.animation")

function card_init(player, props)
    local action = Action.new(player,"CHARACTER_SWING_HAND")
    action.on_execute_func = function(self, user)
        local hit_props = HitProps.new(
            props.damage,
            props.hit_flags,
            props.element,
            user:context(),
            Drag.None
        )
        -- allow customizing stun duration (frames)
        hit_props.status_durations = hit_props.status_durations or {}
        hit_props.status_durations[Hit.Paralyze] = 50
        create_thunder_component(player, hit_props) --Create the component, this will inject it as well.
    end
    return action
end

function create_thunder_component(player, props)
    if not player or player and player:deleted() then return end

    local comp = player:create_component(Lifetime.ActiveBattle)
    comp.count = 3
    -- make it slightly faster by reducing attack cooldowns, but lengthen highlight time
    comp.attack_cooldown_max = 0
    -- increase highlight duration so the preview highlight stays visible longer before a strike
    comp.highlight_cooldown_max = 45
    comp.highlight_cooldown = 0
    comp.initial_cooldown = 0 
    comp.attack_cooldown = 0
    comp.owner = player
    comp.accuracy_chance = 100 
    comp.tile_list = {} 
    comp.create_once = true
    comp.next_tile = nil
    comp.desired_cooldown = 0  
    comp.props = props

    comp.stored_team = player:team()
    comp.enemy_filter = function(character)
        return character:team() ~= comp.stored_team
    end

    for x = 1, 6 do
        for y = 1, 3 do
            local desired_tile = Field.tile_at(x, y)
            if desired_tile and not desired_tile:is_edge() and not player:is_team(desired_tile:team()) then
                table.insert(comp.tile_list, desired_tile)
            end
        end
    end

    comp.on_update_func = function(self)
        if self.owner:deleted() then return end
        if self.count <= 0 then
            self:eject()
            return
        end

        if self.initial_cooldown > 0 then
            self.initial_cooldown = self.initial_cooldown - 1
            return
        end

        if self.next_tile ~= nil then
            self.next_tile:set_highlight(Highlight.Flash)
        end

        if self.highlight_cooldown <= 0 then
            if math.random(1, 100) <= self.accuracy_chance then
                -- prefer nearest character only (ignore obstacles)
                local char_list = Field.find_nearest_characters(self.owner, self.enemy_filter)
                local target = (char_list and char_list[1]) or nil

                if target ~= nil then
                    self.next_tile = target:current_tile()
                else
                    self.next_tile = self.tile_list[math.random(1, #self.tile_list)]
                end
            else
                self.next_tile = self.tile_list[math.random(1, #self.tile_list)]
            end
            -- ensure the attack waits so the highlight is visible first
            self.attack_cooldown = self.highlight_cooldown_max
            self.highlight_cooldown = self.highlight_cooldown_max
        else
            self.highlight_cooldown = self.highlight_cooldown - 1
        end

        if self.attack_cooldown <= self.desired_cooldown and self.next_tile ~= nil then
            self.count = self.count - 1
            self.attack_cooldown = self.attack_cooldown_max
            Field.spawn(create_thunder(self.owner, self.props), self.next_tile)
        else
            self.attack_cooldown = self.attack_cooldown - 1
        end
    end
end

function create_thunder(player, props)
    if not player or player and player:deleted() then return end

    local spell = Spell.new(player:team())
    -- track whether we've spawned the spark for this strike (persist for spell lifetime)
    spell._spark_spawned = false
    spell:set_hit_props(props)
    spell:set_texture(THUNDER_TEXTURE)

    local anim = spell:animation()
    anim:load(THUNDER_ANIM)
    anim:set_state("DEFAULT")
    anim:on_complete(function() spell:erase() end)

    spell.on_spawn_func = function()
        Resources.play_audio(THUNDER_SFX)
    end

    spell.on_update_func = function(self)

        local tile = self:current_tile()
        local has_targets = false

        if tile then
            if #tile:find_characters(function() return true end) > 0 then
                has_targets = true
            elseif #tile:find_obstacles(function() return true end) > 0 then
                has_targets = true
            end
        end

        self:attack_tile()

        if not has_targets and tile and not self._spark_spawned then
            local particle = bn_helpers.HitParticle.new("ELEC", math.random(-1, 1), 0)
            -- override default shared sheet with custom per-card ELEC effect
            particle:set_texture(ELEC_CUSTOM_TEXTURE)
            local p_anim = particle:animation()
            p_anim:load(ELEC_CUSTOM_ANIM)
            p_anim:set_state("ELEC")
            p_anim:on_complete(function() particle:erase() end)
            Field.spawn(particle, tile)
            self._spark_spawned = true
        end
    end

    spell.on_attack_func = function(self, other)
        local tile = nil

        if other and not other:deleted() then
            local ot = other:current_tile()
            if ot then tile = ot end
        end

        if not tile then
            tile = self:current_tile()
        end

        if tile and not self._spark_spawned then
            local particle = bn_helpers.HitParticle.new("ELEC", math.random(1,1), 0)
            particle:set_texture(ELEC_CUSTOM_TEXTURE)
            local p_anim = particle:animation()
            p_anim:load(ELEC_CUSTOM_ANIM)
            p_anim:set_state("ELEC")
            p_anim:on_complete(function() particle:erase() end)
            Field.spawn(particle, tile)
            self._spark_spawned = true
        end
    end

    spell.can_move_to_func = function(tile)
        return true
    end

    return spell
end                                                            