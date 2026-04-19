---@type dev.konstinople.library.stage_augment
local StageAugmentLib = require("dev.konstinople.library.stage_augment")

---@param augment Augment
function augment_init(augment)
  local user = augment:owner()
  StageAugmentLib.set_stage(user, function(tile)
    if tile:y() == math.floor(Field.height() / 2) then
      tile:set_state(TileState.Grass)
    else
      local passed = 0
      local check_tiles = { tile:get_tile(Direction.Left, 1), tile:get_tile(Direction.Right, 1) }

      for i = 1, #check_tiles, 1 do
        if tile == nil or check_tiles[i] == nil then goto continue end
        if tile:is_edge() or check_tiles[i]:is_edge() then goto continue end
        if tile:team() ~= check_tiles[i]:team() then goto continue end


        passed = passed + 1

        ::continue::
      end

      if passed == 2 then
        tile:set_state(TileState.Grass)
      end

      passed = 0
    end
  end)
end
