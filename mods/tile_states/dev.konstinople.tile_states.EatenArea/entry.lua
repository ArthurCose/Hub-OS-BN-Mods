local reserver = Artifact.new()
reserver:enable_sharing_tile(false)

---@param custom_state CustomTileState
function tile_state_init(custom_state)
  custom_state.on_set_func = function(self, tile)
    tile:reserve_for(reserver)
  end

  custom_state.on_replace_func = function(self, tile)
    tile:remove_reservation_for(reserver)
  end

  custom_state.can_replace_func = function(self, tile, tile_state)
    return false
  end
end
