---@type dev.konstinople.library.stage_augment
local StageAugmentLib = require("dev.konstinople.library.stage_augment")

---@param augment Augment
function augment_init(augment)
  local backrow = math.random(1, 2)

  StageAugmentLib.set_stage(augment:owner(), function(tile)
    if not tile or tile:is_edge() then return end

    if tile:team() == Team.Other then
      if math.random(1, 16) <= 10 then tile:set_state(TileState.Lava) end
      return
    end

    if backrow == 1 then
      local newtile = tile:get_tile(Direction.reverse(tile:facing()), 1)
      if newtile == nil then return end
      if newtile:is_edge() then tile:set_state(TileState.Lava) end
    else
      local newtile = tile:get_tile(tile:facing(), 1)
      if newtile == nil then return end
      if newtile:team() ~= tile:team() then tile:set_state(TileState.Lava) end
    end
  end)
end
