local bn_assets = require("BattleNetwork.Assets")

local HIT_TEXTURE = bn_assets.load_texture("bn6_hit_effects.png")
local HIT_ANIM_PATH = bn_assets.fetch_animation_path("bn6_hit_effects.animation")

local BLADE_TEXTURE = Resources.load_texture("blade.png")
local BLADE_ANIM_PATH = "blade.animation"

local active_tiles = {}
local spells = {}

local function check_target(entity)
    -- Doesn't activate for random spells passing by.
    if Spell.from(entity) ~= nil then return false end

    -- Also does not activate for non-living entities.
    if Living.from(entity) == nil then return false end

    -- The ability to float over holes negates the pressure plate effect of this trap, bypassing it.
    if entity:ignoring_hole_tiles() == true then return false end

    -- Can't detect a hittable foe? Don't bother.
    if entity:hittable() == false then return false end

    -- Sounds like we can smack 'em with a sword! Hell yeah.
    return true
end

local function spawn_spell(tile)
    spells[tile] = true

    local spell = Spell.new(Team.Other)

    spell:set_hit_props(
        HitProps.new(
            100,
            Hit.Flinch,
            Element.Sword
        )
    )

    spell._timer = 0
    spell._start_attacking = false

    spell:set_texture(BLADE_TEXTURE)

    spell:sprite():set_never_flip(true)

    local spell_animation = spell:animation()
    spell_animation:load(BLADE_ANIM_PATH)

    local rear_sprite = Artifact.new(Team.Other)

    rear_sprite:set_texture(BLADE_TEXTURE)

    local node_animation = rear_sprite:animation()
    node_animation:load(BLADE_ANIM_PATH)

    rear_sprite:sprite():set_never_flip(true)

    rear_sprite:sprite():set_layer(4)

    spell_animation:set_state("HIDE")
    spell_animation:set_playback(Playback.Loop)

    node_animation:set_state("HIDE")
    node_animation:set_playback(Playback.Loop)

    spell:sprite():set_layer(-4)

    spell._can_erase = false
    spell._ending = false

    spell.on_update_func = function()
        if spell._ending == true then return end

        if spell._can_erase == true then
            spell_animation:set_state("ERUPT_FRONT")
            spell_animation:set_playback(Playback.Reverse)

            node_animation:set_state("ERUPT_REAR")
            node_animation:set_playback(Playback.Reverse)

            spell_animation:on_complete(function()
                spell:delete()
            end)

            spell._can_erase = false
            spell._start_attacking = false
            spell._ending = true

            return
        end

        if spell._ending == false then
            local list = tile:find_entities(function(e)
                return check_target(e)
            end)

            if #list == 0 then
                spell._can_erase = true
            end
        end

        if spell._start_attacking == true then
            spell:attack_tile(spell:current_tile())
        end

        if spell._timer == 16 then
            spell_animation = spell:animation()

            spell_animation:set_state("ERUPT_FRONT")
            spell_animation:set_playback(Playback.Once)

            node_animation:set_state("ERUPT_REAR")
            node_animation:set_playback(Playback.Once)

            spell._start_attacking = true
        end

        spell._timer = spell._timer + 1
    end

    spell.on_delete_func = function()
        rear_sprite:erase()
        spells[tile] = false
        active_tiles[tile] = false
        spell:erase()
    end

    spell.on_collision_func = function()
        local fx = Artifact.new()

        fx:set_texture(HIT_TEXTURE)

        local fx_animation = fx:animation()

        fx_animation:load(HIT_ANIM_PATH)

        fx_animation:set_state("SPARK_2")

        fx_animation:on_complete(function() fx:erase() end)

        fx:sprite():set_layer(-4)

        fx:set_offset(math.random(-12, 12), math.random(-8, 8))

        Field.spawn(fx, tile)
    end

    Field.spawn(rear_sprite, tile)
    Field.spawn(spell, tile)
end

function tile_state_init(custom_state)
    custom_state.on_entity_enter_func = function(self, entity)
        local can_activate = check_target(entity)

        if can_activate == false then return end

        local is_active = active_tiles[entity:current_tile()]

        if is_active ~= true then
            active_tiles[entity:current_tile()] = true
        end
    end

    custom_state.on_update_func = function(self, tile)
        -- No entity has activated this trap.
        if active_tiles[tile] ~= true then return end

        -- An entity has activated this trap and a spell is spawning.
        -- Repeated activations would occur every frame without this check.
        -- DO NOT REMOVE.
        if spells[tile] == true then return end

        -- Spawn a spell and mark the tile as updating with that spell.
        -- This will deal damage and provide the attacking function of the trap.
        spawn_spell(tile)
    end

    custom_state.on_replace_func = function(self, tile)
        active_tiles[tile] = false
    end
end
