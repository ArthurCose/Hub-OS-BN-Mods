local CHAOS_STAGE_TILE_POOL = {
  TileState.Normal,
  TileState.Cracked,
  TileState.Broken,
  TileState.TShadow,
  TileState.SpikesLDR,
  TileState.SalveLDR,
  TileState.SwordLDR,
  TileState.ShieldLDR,
  TileState.SwordTrap,
  TileState.Magnet,
  TileState.Sand,
  TileState.Metal,
  TileState.Volcano,
  TileState.Brambles,
  TileState.Lava,
  TileState.Sea,
  TileState.Grass,
  TileState.Holy,
  TileState.Ice,
  TileState.Poison,
  TileState.Sol,
  TileState.Eclipse,
  TileState.Weak,
  TileState.Conc,
  TileState.GohanMagnet,
}
local GENERATION_SFX = require("BattleNetwork.Assets").load_audio("confirm_chime.ogg")

local function valid_tile_pool()
  local pool = {}

  for _, tile_state in ipairs(CHAOS_STAGE_TILE_POOL) do
    if tile_state ~= nil then
      table.insert(pool, tile_state)
    end
  end

  return pool
end

---@param augment Augment
function augment_init(augment)
  local player = augment:owner()
  local component = player:create_component(Lifetime.ActiveBattle)
  local tile_pool = valid_tile_pool()
  ---@type Tile?
  local last_tile = nil

  component.on_update_func = function()
    local current_tile = player:current_tile()

    if last_tile == current_tile then
      return
    end

    if last_tile and last_tile:state() ~= TileState.Broken then
      local roll = math.random(1, 4)

      if roll == 1 and #tile_pool > 0 then
        local target_tile_state = tile_pool[math.random(1, #tile_pool)]
        last_tile:set_state(target_tile_state)
        if GENERATION_SFX then
          Resources.play_audio(GENERATION_SFX)
        end
      end
    end

    last_tile = current_tile
  end

  player:boost_augment("BattleNetwork.Bugs.EmotionFlicker", 1)

  augment.on_delete_func = function()
    player:boost_augment("BattleNetwork.Bugs.EmotionFlicker", -1)
    component:eject()
  end
end
