local bn_assets = require("BattleNetwork.Assets")
local CubesAndBoulders = require("BattleNetwork6.Libraries.CubesAndBoulders")

---@param entity Entity
---@param tile Tile
local function try_apply_concrete(entity, tile)
  -- キャラクター（プレイヤーと敵）を対象
  if not Character.from(entity) then return end
  
  -- フロートシューズで無効化できる
  if entity:ignoring_negative_tile_effects() then return end
  
  -- Concreteステータスを付与（180フレーム）
  entity:apply_status(Hit.Concrete, 180)
  
  -- ノーマルタイルに戻す
  tile:set_state(TileState.Normal)
end

---@param entity Entity
---@param tile Tile
local function try_convert_obstacle(entity, tile)
  -- 置物のみ対象
  if not Obstacle.from(entity) or not entity:owner() then return end
  
  -- 古い置物を削除
  entity:delete()
  entity:erase()
  
  -- 先にタイルをNormalに戻す
  tile:set_state(TileState.Normal)
  
  -- 1フレーム後にRockCubeを生成（元の置物が完全に削除されるまで待つ）
  local spawn_artifact = Artifact.new()
  spawn_artifact:hide()
  
  local frame_count = 0
  spawn_artifact.on_update_func = function()
    frame_count = frame_count + 1
    if frame_count == 1 then
      -- RockCubeを新しく作成
      local RockCubeTemplate = CubesAndBoulders.new_rock_cube()
      RockCubeTemplate:set_duration(1800)
      
      local cube = RockCubeTemplate:create_obstacle()
      Field.spawn(cube, tile)
      spawn_artifact:erase()
    end
  end
  
  Field.spawn(spawn_artifact, tile)
end

---@param custom_state CustomTileState
function tile_state_init(custom_state)
  -- 毎フレーム更新（時間停止中は呼ばれない）
  custom_state.on_update_func = function(self, tile)
    -- プレイヤーにConcreteステータスを付与
    tile:find_characters(function(entity)
      try_apply_concrete(entity, tile)
      return false
    end)
    
    -- 置物をRockCubeに変換
    tile:find_obstacles(function(entity)
      try_convert_obstacle(entity, tile)
      return false
    end)
  end
end
