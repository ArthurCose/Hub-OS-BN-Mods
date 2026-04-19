---@type dev.konstinople.library.stage_augment
local StageAugmentLib = require("dev.konstinople.library.stage_augment")

---@param augment Augment
function augment_init(augment)
  StageAugmentLib.set_stage(augment:owner(), function(tile)
    if not tile or tile:is_edge() then return end

    if tile:team() == Team.Other then
      if math.random(1, 16) <= 10 then tile:set_state(TileState.Holy) end
      return
    end

    if tile:team() == augment:owner():team() then tile:set_state(TileState.Holy) end

    if math.random(1, 16) >= 12 then
      local newtiles = Field.find_tiles(function(newtile)
        if newtile:is_edge() then return false end
        if newtile:team() == Team.Other then return false end
        if newtile:state() == TileState.Holy then return false end

        return newtile:team() ~= tile:team()
      end)

      newtiles[math.random(1, #newtiles)]:set_state(TileState.Holy)
    end
  end)
end
