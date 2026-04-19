---@type dev.konstinople.library.stage_augment
local StageAugmentLib = require("dev.konstinople.library.stage_augment")

---@param augment Augment
function augment_init(augment)
  StageAugmentLib.set_stage(augment:owner(), function(tile)
    if math.random(1, 16) == 16 then return end

    tile:set_state(TileState.Metal)
  end)
end
