---@class dev.konstinople.library.field_math
local Lib = {}

---Converts an offset relative to a tile to a global position
---@param tile Tile
---@param offset_x number
---@param offset_y number
function Lib.local_to_global(tile, offset_x, offset_y)
  local TILE_W = Tile:width()
  local TILE_H = Tile:height()

  local global_x = (tile:x() + 0.5) * TILE_W + offset_x
  local global_y = (tile:y() + 0.5) * TILE_H + offset_y

  return global_x, global_y
end

---Resolves the tile for a global position
---@param global_x number
---@param global_y number
function Lib.global_to_tile(global_x, global_y)
  local TILE_W = Tile:width()
  local TILE_H = Tile:height()

  return Field.tile_at(global_x // TILE_W, global_y // TILE_H)
end

---Resolves the tile for a global position
---
---Never returns nil
---@param global_x number
---@param global_y number
function Lib.global_to_tile_clamped(global_x, global_y)
  local TILE_W = Tile:width()
  local TILE_H = Tile:height()

  global_x, global_y = Lib.clamp_global_to_field(global_x, global_y)

  return Field.tile_at(global_x // TILE_W, global_y // TILE_H) --[[@as Tile]]
end

---Converts a global position to an offset relative to a specific tile
---@param tile Tile
---@param global_x number
---@param global_y number
function Lib.global_to_relative(tile, global_x, global_y)
  local TILE_W = Tile:width()
  local TILE_H = Tile:height()

  local local_x = global_x - (tile:x() + 0.5) * TILE_W
  local local_y = global_y - (tile:y() + 0.5) * TILE_H

  return local_x, local_y
end

local function clamp(value, min, max)
  return math.max(math.min(value, max), min)
end

---Restricts a global position to the bounds of the field, includes edge tiles
---@param global_x number
---@param global_y number
function Lib.clamp_global_to_field(global_x, global_y)
  local W = Field.width() * Tile:width()
  local H = Field.height() * Tile:height()


  return clamp(global_x, 0, W - 1), clamp(global_y, 0, H - 1)
end

return Lib
