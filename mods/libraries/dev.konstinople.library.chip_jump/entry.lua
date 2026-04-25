---@class dev.konstinople.library.chip_jump
local Lib = {
  PREFIX = "JUMP:",
}

---@param s string
---@param separator string
local function read_until(s, separator)
  local start_index, end_index = s:find(separator)
  return s:sub(1, start_index - 1), s:sub(end_index + 1)
end

---Parses a tag with the format `JUMP:X0_X1_Y0_Y1`
---
---`*` is processed as either -infinity or infinity.
---@param tag string
---@return number x0, number x1, number y0, number y1
function Lib.range_from_tag(tag)
  local x0, x1 = -math.huge, math.huge
  local y0, y1 = -math.huge, math.huge

  local remaining_tag = tag:sub(#Lib.PREFIX + 1)
  local value_str

  value_str, remaining_tag = read_until(remaining_tag, "_")
  x0 = tonumber(value_str) or x0

  value_str, remaining_tag = read_until(remaining_tag, "_")
  x1 = tonumber(value_str) or x1

  value_str, remaining_tag = read_until(remaining_tag, "_")
  y0 = tonumber(value_str) or y0

  y1 = tonumber(remaining_tag) or y1

  return x0, x1, y0, y1
end

---Parses ranges for any tags starting with `JUMP:` and an iterator for the results.
---
---Output is not clamped or contextualized.
---@param tags string[]
---@return fun(): number, number, number, number
function Lib.iterate_ranges_from_tags(tags)
  local i = 1

  return function()
    while true do
      local tag = tags[i]
      i = i + 1

      if not tag then
        ---@diagnostic disable-next-line: missing-return-value, return-type-mismatch
        return
      end

      if tag:sub(1, #Lib.PREFIX) == Lib.PREFIX then
        return Lib.range_from_tag(tag)
      end
    end
  end
end

---Parses ranges for any tags starting with `JUMP:` and returns a list of packed results.
---
---Output is not clamped or contextualized.
---@param tags string[]
---@return [number, number, number, number][]
function Lib.ranges_from_tags(tags)
  local ranges = {}

  for x0, x1, y0, y1 in Lib.iterate_ranges_from_tags(tags) do
    ranges[#ranges + 1] = { x0, x1, y0, y1 }
  end

  return ranges
end

---Rewrites a range using the user's facing direction and a target tile.
---
---Output is not clamped.
---@param user_facing Direction
---@param target_or_tile Entity|Tile
---@param x0 number
---@param x1 number
---@param y0 number
---@param y1 number
function Lib.rewrite_range(user_facing, target_or_tile, x0, x1, y0, y1)
  if user_facing == Direction.Left then
    x0, x1 = -x1, -x0
  end

  local target_tile

  if target_or_tile.id then
    -- tiles don't have IDs
    target_tile = (target_or_tile --[[@as Entity]]):current_tile()
  else
    target_tile = target_or_tile --[[@as Tile]]
  end

  local target_x = target_tile:x()
  local target_y = target_tile:y()

  return
      x0 + target_x,
      x1 + target_x,
      y0 + target_y,
      y1 + target_y
end

---Clamps a range to the field size, avoid using before `Lib.rewrite_range()`.
---@param x0 number
---@param x1 number
---@param y0 number
---@param y1 number
function Lib.clamp_range(x0, x1, y0, y1)
  return
      math.max(x0, 0),
      math.min(x1, Field.width() - 1),
      math.max(y0, 0),
      math.min(y1, Field.height() - 1)
end

---Returns non empty tile pools for each tag in the order they appear in the list.
---
---The same tile may appear multiple times in the same or different pools.
---@param tags string[]
---@param facing Direction
---@param targets_or_tiles Entity[] | Tile[] | Entity
---@param validate fun(Tile): boolean
---@return Tile[][]
function Lib.tile_pools_for_tags(tags, facing, targets_or_tiles, validate)
  local pools = {}

  if targets_or_tiles.id then
    targets_or_tiles = { targets_or_tiles --[[@as Entity]] }
  end

  for x0, x1, y0, y1 in Lib.iterate_ranges_from_tags(tags) do
    local pool = {}

    for _, target_tile in ipairs(targets_or_tiles) do
      -- using local to avoid overwriting the range for the second iteration
      local x0, x1, y0, y1 = Lib.rewrite_range(facing, target_tile, x0, x1, y0, y1)
      x0, x1, y0, y1 = Lib.clamp_range(x0, x1, y0, y1)

      for x = x0, x1 do
        for y = y0, y1 do
          local tile = Field.tile_at(x, y)

          if tile and validate(tile) then
            pool[#pool + 1] = tile
          end
        end
      end
    end

    if #pool > 0 then
      pools[#pools + 1] = pool
    end
  end

  return pools
end

---Returns a single tile pool.
---
---The same tile may appear multiple times.
---@param tags string[]
---@param targets_or_tiles Entity[] | Tile[] | Entity
---@param validate fun(Tile): boolean
---@return Tile[]
function Lib.single_pool_for_tags(tags, facing, targets_or_tiles, validate)
  local pool = {}

  if targets_or_tiles.id then
    targets_or_tiles = { targets_or_tiles --[[@as Entity]] }
  end

  for x0, x1, y0, y1 in Lib.iterate_ranges_from_tags(tags) do
    for _, target in ipairs(targets_or_tiles) do
      -- using local to avoid overwriting the range for the second iteration
      local x0, x1, y0, y1 = Lib.rewrite_range(facing, target, x0, x1, y0, y1)
      x0, x1, y0, y1 = Lib.clamp_range(x0, x1, y0, y1)

      for x = x0, x1 do
        for y = y0, y1 do
          local tile = Field.tile_at(x, y)

          if not tile and validate(tile) then
            pool[#pool + 1] = tile
          end
        end
      end
    end
  end

  return pool
end

return Lib
