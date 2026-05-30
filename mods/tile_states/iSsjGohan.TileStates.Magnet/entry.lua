local CONVEYOR_WAIT_DELAY = 16
local CONVEYOR_SLIDE_DURATION = 4

---@param custom_state CustomTileState
function tile_state_init(custom_state)
    local tracking = {}

    custom_state.on_entity_leave_func = function(self, entity)
        tracking[entity:id()] = 0
    end

    ---@param entity Entity
    local entity_update = function(entity)
        if entity:ignoring_negative_tile_effects() then return end
        if entity:has_defense(DefensePriority.Barrier) then return end
        if entity:is_moving() then
            -- reset tracking
            tracking[entity:id()] = 0
            return
        end

        local direction = nil
        local current_tile = entity:current_tile()

        -- Do not drag if already on a magnet tile
        if current_tile:state() == TileState.GohanMagnet then return end

        local up_tile = current_tile:get_tile(Direction.Up, 1)
        local down_tile = current_tile:get_tile(Direction.Down, 1)
        local left_tile = current_tile:get_tile(Direction.Left, 1)
        local right_tile = current_tile:get_tile(Direction.Right, 1)
        local directions = { Direction.Up, Direction.Down, Direction.Left, Direction.Right }
        local tiles = { up_tile, down_tile, left_tile, right_tile }
        local deleted_tiles = {}
        local deleted_directions = {}

        for _ = 0, #tiles do
            local rng = math.random(1, #tiles)
            local current_check = tiles[rng]
            if current_check and current_check:state() == TileState.GohanMagnet then
                direction = directions[rng]
                break
            else
                table.remove(tiles, rng)
                table.remove(directions, rng)
                deleted_tiles[#deleted_tiles + 1] = current_check
                deleted_directions[#deleted_directions + 1] = directions[rng]
            end
        end

        for _, tile in pairs(deleted_tiles) do
            tiles[#tiles + 1] = tile
        end
        deleted_tiles = {}

        for _, dir in pairs(deleted_directions) do
            directions[#directions + 1] = dir
        end
        deleted_directions = {}

        if direction == nil then return end

        -- get and update movement tracking
        local elapsed_since_movement = tracking[entity:id()] or 0
        tracking[entity:id()] = elapsed_since_movement + 1

        if elapsed_since_movement < CONVEYOR_WAIT_DELAY then return end

        local dest = current_tile:get_tile(direction, 1)

        if not entity:can_move_to(dest) then return end

        entity:slide(dest, CONVEYOR_SLIDE_DURATION)
    end

    ---@param tile Tile
    custom_state.on_update_func = function(self, tile)
        Field.find_characters(function(entity)
            entity_update(entity)
            return false
        end)
    end
end
