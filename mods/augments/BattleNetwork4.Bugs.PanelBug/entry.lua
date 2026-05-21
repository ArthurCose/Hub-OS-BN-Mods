local states = { TileState.Cracked, TileState.Dark, TileState.Poison }

---@param augment Augment
function augment_init(augment)
  local player = augment:owner()
  local component = player:create_component(Lifetime.ActiveBattle)
  ---@type Tile?
  local last_tile = nil

  component.on_update_func = function()
    local current_tile = player:current_tile()

    if last_tile == current_tile then
      return
    end

    local rng = math.random(1, 4)
    if rng ~= 4 then return end

    if last_tile and last_tile:state() ~= TileState.Broken then
      local state = states[math.min(3, augment:level())]

      if state == TileState.Cracked and last_tile:state() == TileState.Cracked then
        last_tile:set_state(TileState.Broken)
      else
        last_tile:set_state(state)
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
