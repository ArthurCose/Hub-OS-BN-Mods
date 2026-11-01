local bn_assets = require("BattleNetwork.Assets")
local SPELL_TEXTURE = Resources.load_texture("ratton_bomb.greyscaled.png")
local SPELL_PALETTE_V1 = Resources.load_texture("ratton_bomb.palette.png")
local SPELL_PALETTE_V2 = Resources.load_texture("ratton_bomb_v2.palette.png")
local SPELL_PALETTE_V3 = Resources.load_texture("ratton_bomb_v2.palette.png")
local SPELL_PALETTE_SP = Resources.load_texture("ratton_bomb_v2.palette.png")
local IDLE_STATE = "IDLE"
local ANGRY_IDLE_STATE = "ANGRY_IDLE"
local ATTACK_STATE = "ATTACK"
local ANGRY_ATTACK_STATE = "ANGRY_ATTACK"

---@class BattleNetwork3.Ratty._RankData
---@field health number
---@field attack number
---@field moves_before_attack number
---@field idle_after_attack number
---@field h_slide_duration number
---@field v_slide_duration number
---@field ratton_h_slide number
---@field ratton_v_slide number
---@field palette string

---@type table<Rank, BattleNetwork3.Ratty._RankData>
local rank_map = {
    [Rank.V1] = {
        health = 40,
        attack = 20,
        moves_before_attack = 6,
        idle_after_attack = 60,
        h_slide_duration = 12,
        v_slide_duration = 8,
        ratton_h_slide = 17,
        ratton_v_slide = 10,
        palette = Resources.load_texture("ratty_v1.palette.png"),
    },
    [Rank.V2] = {
        health = 100,
        attack = 50,
        moves_before_attack = 5,
        idle_after_attack = 40,
        h_slide_duration = 10,
        v_slide_duration = 6,
        ratton_h_slide = 13,
        ratton_v_slide = 8,
        palette = Resources.load_texture("ratty_v2.palette.png"),
    },
    [Rank.V3] = {
        health = 160,
        attack = 80,
        moves_before_attack = 4,
        idle_after_attack = 30,
        h_slide_duration = 8,
        v_slide_duration = 5,
        ratton_h_slide = 11,
        ratton_v_slide = 7,
        palette = Resources.load_texture("ratty_v3.palette.png"),
    },
    [Rank.SP] = {
        health = 230,
        attack = 150,
        moves_before_attack = 4,
        idle_after_attack = 20,
        h_slide_duration = 8,
        v_slide_duration = 5,
        ratton_h_slide = 11,
        ratton_v_slide = 7,
        palette = Resources.load_texture("ratty_sp.palette.png"),
    },
}

local IDLE_BETWEEN_MOVES = 14
local IDLE_BETWEEN_MOVES_ANGRY = 4

-- Use a prebuilt function to build the ratton. While not necessary for this
-- Particular enemy, I feel it should be standard practice to segment attacks
-- In to other functions, as sometimes you need to create an attack multiple
-- Times. So, you'll want it in a function that declares the code once,
-- Instead of repeating the code each time.
---@param ratty Entity
---@param rank_data BattleNetwork3.Ratty._RankData
local function create_ratton(ratty, rank_data)
    -- Ratty itself is input as the argument, so we can get various facts about it.
    local spell = Obstacle.new(ratty:team())
    spell:set_facing(ratty:facing()) -- Make sure the spell faces the right way. Must face the same way as the ratty so it looks at the player.
    spell:set_height(14)
    spell:ignore_negative_tile_effects()

    local direction = spell:facing() -- Store the facing. This will be used later to determine the spell's travel direction.

    -- Load and Set the texture. We're using palettes here, so we use a greyscaled texture. Palette determination comes in a bit.
    -- The palette decision is because the bomb changes color depending on the rank of the Ratty.
    spell:set_texture(SPELL_TEXTURE)

    -- Get, load, and refresh the animation. You refresh so it doesn't show the entire sheet.
    local spell_anim = spell:animation()
    spell_anim:load("ratton_bomb.animation")
    spell_anim:set_state("DEFAULT")

    -- Set the properties of the attack. Refer to Ratty's stored attack value.
    -- Ratton Bombs should make the target Flinch, have Impact (be stopped by barriers), and grant mercy invulnerability (Flash) on hit.
    -- They are Null element by default. They rely on the Ratty's hit context.
    -- They do not inflict Drag. Would be funny to see, though.
    spell:set_hit_props(
        HitProps.new(
            rank_data.attack,
            Hit.Flinch | Hit.Flash,
            Element.None,
            ratty:context()
        )
    )
    -- I don't know if this is accurate, but I took a guess that a Ratton has about 10 health.
    spell:set_health(10)

    -- Rattons can share tiles. This lets the obstacle collide with other obstacles and players and stuff. I hope.
    spell:enable_sharing_tile(true)

    -- Make sure it draws over other things it collides with.
    spell:sprite():set_layer(-2)

    -- Determine the palette to use, based on the Ratty's rank.
    local rank = ratty:rank()
    if rank == Rank.V2 then
        spell:set_palette(SPELL_PALETTE_V2)
    elseif rank == Rank.V3 then
        spell:set_palette(SPELL_PALETTE_V3)
    elseif rank == Rank.SP then
        spell:set_palette(SPELL_PALETTE_SP)
    else
        -- As a failsafe, put the V1 Palette under an Else statement.
        -- This way, if the rank is V1 *or any other, invalid rank* than the above ranks,
        -- We still get a visible bomb.
        spell:set_palette(SPELL_PALETTE_V1)
    end

    -- When the spell collides, trigger its delete function. We want to blow up and erase it at that point.
    spell.on_collision_func = function(self, other)
        local explosion = Explosion.new()
        Field.spawn(explosion, self:current_tile())

        self:erase()
    end

    spell.on_delete_func = function(self)
        -- If the tile is an edge or broken tile, use a Mob Move effect to get rid of it without "exploding", as it didn't attack.
        local fx = bn_assets.MobMove.new("SMALL_END")
        local movement_offset = self:movement_offset()
        fx:set_offset(movement_offset.x, movement_offset.y)
        Field.spawn(fx, self:current_tile())

        self:erase()
    end

    -- This is fun. Filter out deleted targets, make sure the target is not the same team as the spell, and the X and Y of the spell & target's tile's aren't the same.
    -- That's it, that's the filter. If it matches all those conditions, return true.
    local same_column_query = function(character)
        if character:hittable() then return false end
        if character:team() == spell:team() then return false end
        if character:current_tile():x() ~= spell:current_tile():x() then return false end
        if character:current_tile():y() == spell:current_tile():y() then return false end
        return true
    end

    -- Can only turn once, so set a boolean to use.
    local has_turned = false

    spell.on_update_func = function(self)
        -- If the bomb is deleted, return and don't do anything else. Wastes processing power otherwise.
        if self:deleted() then return end

        -- Store the current tile since we call it a fair bit.
        local cur_tile = self:current_tile()

        -- This line is important, it means the spell can attack.
        cur_tile:attack_entities(self)

        -- Highlight the tile we're attacking, for a little help in the chaos of some battles.
        cur_tile:set_highlight(Highlight.Solid)

        -- If it's an unwalkable tile, and we're sliding and not already deleted, then self-delete. We'll puff out of existence.
        if not cur_tile:is_walkable() then
            self:delete()
            return
        end

        -- If we're not moving, then we need to move.
        if not self:is_moving() then
            -- The destination is the direction we're facing, 1 tile over at a time.
            local dest = self:get_tile(direction, 1)

            if not dest then
                self:delete()
                return
            end

            -- If we haven't turned, we can run the search. Don't run it if we have turned, as it would be a waste of processing power, however little.
            -- At least, a bigger one than checking a boolean, I feel.
            if not has_turned then
                -- While I could write a sorting check for every character it finds in this list to determine who to turn towards
                -- In the case of multiple found characters, for now it's faster and easier to assume 1 player is the target and
                -- Target the first entry in the list.
                local target = Field.find_characters(same_column_query)[1]

                if target then
                    -- If the Y is less, they're above you. If it's more, they're below you.
                    if target:current_tile():y() < cur_tile:y() then
                        direction = Direction.Up
                    else
                        direction = Direction.Down
                    end

                    -- Change direction and thus destination.
                    dest = self:get_tile(direction, 1)

                    -- Set has_turned so that we don't do this again. If warp step is ever added it could confuse the rattons.
                    has_turned = true
                elseif dest:is_edge() then
                    local y = spell:current_tile():y()
                    local half_field_h = Field.height() // 2

                    if y == half_field_h then
                        -- tiebreaker coinflip
                        y = y + math.random(0, 1) * 2 - 1
                    end

                    if half_field_h < y then
                        direction = Direction.Up
                    else
                        direction = Direction.Down
                    end

                    dest = self:get_tile(direction, 1)
                    has_turned = true
                end
            end

            -- Do the slide.
            local slide_speed = rank_data.ratton_h_slide

            if has_turned then
                slide_speed = rank_data.ratton_v_slide
            end

            self:slide(dest, slide_speed)
        end
    end

    spell.can_move_to_func = function()
        return true
    end

    return spell
end

local direction_table = { Direction.Up, Direction.Down, Direction.Left, Direction.Right }

---@param self Entity
function character_init(self)
    self:set_texture(Resources.load_texture("ratty.greyscaled.png"))
    local anim = self:animation()
    anim:load("ratty.animation")
    anim:set_state(IDLE_STATE)
    anim:set_playback(Playback.Loop)
    self:set_height(20)
    self:set_name("Ratty")


    local rank = self:rank()
    local rank_data = rank_map[rank] or rank_map[Rank.V1]

    self:set_health(rank_data.health)
    self:set_palette(rank_data.palette)

    self:add_aux_prop(StandardEnemyAux.new())

    local idle_state = IDLE_STATE
    local attack_state = ATTACK_STATE
    local current_moves = 0
    local has_changed_pattern = false
    local random_move_direction = Direction.None
    local can_spawn_ratton = true
    local remaining_idle_time = 0
    ---@type Tile?
    local reserved_tile
    local idle_between_moves = IDLE_BETWEEN_MOVES

    self.on_spawn_func = function()
        remaining_idle_time = idle_between_moves
    end

    self.on_update_func = function(self)
        if self:is_moving() then return end

        if reserved_tile then
            reserved_tile:remove_reservation_for(self)
            reserved_tile = nil
        end

        if self:health() <= math.floor(self:max_health() / 2) and not has_changed_pattern then
            idle_between_moves = IDLE_BETWEEN_MOVES_ANGRY
            idle_state = ANGRY_IDLE_STATE
            attack_state = ANGRY_ATTACK_STATE

            anim:set_state(idle_state)
            anim:set_playback(Playback.Loop)

            has_changed_pattern = true
        end

        if remaining_idle_time > 0 then
            remaining_idle_time = remaining_idle_time - 1
            return
        end

        if current_moves <= rank_data.moves_before_attack then
            random_move_direction = direction_table[math.random(1, #direction_table)]

            local next_tile = self:get_tile(random_move_direction, 1)

            if next_tile and self:can_move_to(next_tile) then
                local is_vertical = Direction.split(random_move_direction) == Direction.None

                local slide_time = rank_data.h_slide_duration

                if is_vertical then
                    slide_time = rank_data.v_slide_duration
                end

                next_tile:reserve_for(self)
                reserved_tile = next_tile
                remaining_idle_time = idle_between_moves

                self:slide(next_tile, slide_time, function()
                    current_moves = current_moves + 1
                end)
            end
        elseif can_spawn_ratton then
            anim:set_state(attack_state)
            anim:set_playback(Playback.Once)

            anim:on_frame(3, function()
                local spawn_tile = self:get_tile(self:facing(), 1)

                if spawn_tile then
                    local ratton = create_ratton(self, rank_data)
                    Field.spawn(ratton, spawn_tile)
                end
            end)

            anim:on_complete(function()
                anim:set_state(idle_state)
                anim:set_playback(Playback.Loop)
                current_moves = 0
                can_spawn_ratton = true
                remaining_idle_time = rank_data.idle_after_attack
            end)
            can_spawn_ratton = false
        end
    end
end
