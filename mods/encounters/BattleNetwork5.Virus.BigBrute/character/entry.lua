---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.ai
local Ai = require("dev.konstinople.library.ai")

local TEXTURE = Resources.load_texture("battle.png")
local ANIM_PATH = "battle.animation"

local FIRE_TEXTURE = bn_assets.load_texture("fire_tower.png")
local FIRE_ANIM_PATH = bn_assets.fetch_animation_path("fire_tower.animation")

local FIRE_SFX = Resources.load_audio("firetower.ogg")

---@generic T
---@param t table<Rank, T>
---@return table<Rank, T>
local function apply_additional_ranks(t)
    t[Rank.Alpha] = t[Rank.V2]
    t[Rank.Beta]  = t[Rank.V3]
    t[Rank.Omega] = t[Rank.V4]
    t[Rank.SP]    = t[Rank.V4]
    t[Rank.EX]    = t[Rank.V5]
    return t
end

local RANK_TO_HP = apply_additional_ranks({
    [Rank.V1] = 120,
    [Rank.V2] = 180,
    [Rank.V3] = 220,
    [Rank.V4] = 250,
    [Rank.V5] = 300,
    [Rank.V6] = 360,
})

local RANK_TO_MOVE_DELAY = apply_additional_ranks({
    [Rank.V1] = 36,
    [Rank.V2] = 32,
    [Rank.V3] = 28,
    -- this is part is made up:
    [Rank.V4] = 24,
    [Rank.V5] = 20,
    [Rank.V6] = 16,
})

local RANK_TO_DAMAGE = apply_additional_ranks({
    [Rank.V1] = 30,
    [Rank.V2] = 60,
    [Rank.V3] = 90,
    [Rank.V4] = 120,
    [Rank.V5] = 160,
    [Rank.V6] = 200,
})


local RANK_TO_PALETTE = apply_additional_ranks({
    [Rank.V1] = Resources.load_texture("v1.palette.png"),
    [Rank.V2] = Resources.load_texture("v2.palette.png"),
    [Rank.V3] = Resources.load_texture("v3.palette.png"),
    [Rank.V4] = Resources.load_texture("v4.palette.png"),
    [Rank.V5] = Resources.load_texture("v5.palette.png"),
    -- [Rank.V6] = Resources.load_texture("v6.palette.png"),
})

---@param entity Entity
local function default_random_tile(entity)
    local tiles = Field.find_tiles(function(tile)
        if not entity:can_move_to(tile) or tile == entity:current_tile() then
            return false
        end

        -- prefers to stay back
        return tile:x() <= 2 or tile:x() >= Field.width() - 3
    end)

    if #tiles == 0 then
        return nil
    end

    return tiles[math.random(#tiles)]
end

---@param entity Entity
local function create_move_factory(entity)
    local function target_tile_callback()
        return default_random_tile(entity)
    end

    return function()
        return bn_assets.MobMoveAction.new(entity, "BIG", target_tile_callback)
    end
end

---@param entity Entity
local function create_setup_factory(entity)
    local function target_tile_callback()
        local rows = {}

        Field.find_characters(function(c)
            if not c:is_team(entity:team()) and c:hittable() then
                rows[c:current_tile():y()] = true
            end

            return false
        end)

        local tiles = Field.find_tiles(function(tile)
            return rows[tile:y()] and entity:can_move_to(tile) and tile ~= entity:current_tile()
        end)

        if #tiles == 0 then
            return
        end

        return tiles[math.random(#tiles)]
    end

    return function()
        return bn_assets.MobMoveAction.new(entity, "BIG", target_tile_callback)
    end
end


local function ignore_for(n, callback)
    return function()
        if n > 0 then
            n = n - 1
        else
            callback()
        end
    end
end

local function spawn_fire(user, damage, tile)
    local spell = Spell.new(user:team())
    spell:set_texture(FIRE_TEXTURE)
    spell:set_hit_props(HitProps.new(
        damage,
        Hit.Flash | Hit.Flinch,
        Element.Fire,
        user:context()
    ))

    spell.on_spawn_func = function()
        Resources.play_audio(FIRE_SFX, AudioBehavior.NoOverlap)
    end

    local animation = spell:animation()
    animation:load(FIRE_ANIM_PATH)
    animation:set_state("SPAWN")


    animation:on_complete(function()
        animation:set_state("LOOP")
        animation:set_playback(Playback.Loop)
        animation:on_complete(ignore_for(3, function()
            animation:set_state("DESPAWN")
            animation:on_complete(function()
                spell:delete()
            end)
        end))
    end)

    spell.on_update_func = function()
        spell:attack_tile()
    end

    spell.on_attack_func = function()
        local particle = bn_assets.HitParticle.new("FIRE")
        particle:set_offset(math.random(-16, 16), 0)
        particle:set_layer(-5)
        Field.spawn(particle, spell:current_tile())
    end

    Field.spawn(spell, tile)
end

---@param character Entity
---@param callback fun(tile: Tile)
local function for_each_target_tile(character, callback)
    ---@param tile Tile?
    local function pass_if_valid(tile, callback)
        if tile and not tile:is_edge() and tile:is_walkable() then
            callback(tile)
        end
    end

    local facing = character:facing()
    pass_if_valid(character:get_tile(facing, 1), callback)
    pass_if_valid(character:get_tile(facing, 2), function(tile)
        callback(tile)

        pass_if_valid(tile:get_tile(Direction.Up, 1), callback)
        pass_if_valid(tile:get_tile(Direction.Down, 1), callback)
    end)
    pass_if_valid(character:get_tile(facing, 3), callback)
end

---@param character Entity
local function create_attack_factory(character)
    local animation = character:animation()
    local damage = RANK_TO_DAMAGE[character:rank()] or RANK_TO_DAMAGE[Rank.V1]

    return function()
        local action = Action.new(character, "ATTACK_START")
        action:set_lockout(ActionLockout.new_sequence())
        action:create_step()

        action.on_execute_func = function()
            character:set_counterable(true)

            -- warn players
            local warning_spells = {}

            for_each_target_tile(character, function(tile)
                local warning_spell = Spell.new()
                warning_spell.on_update_func = function()
                    warning_spell:current_tile():set_highlight(Highlight.Flash)
                end
                warning_spells[#warning_spells + 1] = warning_spell
            end)

            local function delete_warnings()
                for _, warning_spell in ipairs(warning_spells) do
                    warning_spell:delete()
                end
            end

            action:on_end(delete_warnings)

            -- play attack animation

            -- plays ATTACK_START 5 times
            animation:set_playback(Playback.Loop)
            animation:on_complete(ignore_for(4, function()
                character:set_counterable(false)

                delete_warnings()

                for_each_target_tile(character, function(tile)
                    spawn_fire(character, damage, tile)
                end)

                -- plays ATTACK 8 times
                animation:set_state("ATTACK")
                animation:set_playback(Playback.Loop)
                animation:on_complete(ignore_for(7, function()
                    action:end_action()
                end))
            end))
        end

        action.on_action_end_func = function()
            character:set_counterable(false)
        end

        return action
    end
end

---@param character Entity
function character_init(character)
    local rank = character:rank()

    character:set_name("BigBrute")
    character:set_height(60)
    character:set_health(RANK_TO_HP[rank] or RANK_TO_HP[Rank.V1])

    character:set_texture(TEXTURE)
    character:set_palette(RANK_TO_PALETTE[rank] or RANK_TO_PALETTE[Rank.V1])

    local animation = character:animation()
    animation:load(ANIM_PATH)
    animation:set_state("CHARACTER_IDLE")
    animation:set_playback(Playback.Loop)

    character.on_idle_func = function()
        if not character:deleted() then
            animation:set_state("CHARACTER_IDLE")
            animation:set_playback(Playback.Loop)
        end
    end

    -- defenses
    character:add_aux_prop(StandardEnemyAux.new())

    local ai = Ai.new_ai(character)

    local move_delay = RANK_TO_MOVE_DELAY[rank] or RANK_TO_MOVE_DELAY[Rank.V1]

    local move_factory = create_move_factory(character)
    local idle_factory = Ai.create_idle_action_factory(character, move_delay, move_delay)
    local attack_idle_factory = Ai.create_idle_action_factory(character, 28, 28)
    local setup_factory = create_setup_factory(character)
    local attack_factory = create_attack_factory(character)

    local plan = ai:create_plan()
    plan:set_action_iter_factory(function()
        return Ai.IteratorLib.chain(
            Ai.IteratorLib.flatten(Ai.IteratorLib.take(math.random(3, 5), function()
                -- move + idle
                return Ai.IteratorLib.chain(
                    Ai.IteratorLib.take(1, move_factory),
                    Ai.IteratorLib.take(1, idle_factory)
                )
            end)),
            Ai.IteratorLib.take(1, setup_factory),
            Ai.IteratorLib.take(1, attack_factory),
            Ai.IteratorLib.take(1, attack_idle_factory)
        )
    end)
end
