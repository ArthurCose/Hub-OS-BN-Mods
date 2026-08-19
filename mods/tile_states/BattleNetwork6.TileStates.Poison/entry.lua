local POISON_DRAIN_INTERVAL = 7
local HIT_PROPS = HitProps.new(
  1,
  Hit.Drain | Hit.NoCounter | Hit.PierceInvis | Hit.RetainIntangible,
  Element.None
)

---@param custom_state CustomTileState
function tile_state_init(custom_state)
  local components = {}

  custom_state.on_entity_enter_func = function(self, entity)
    if not Character.from(entity) then
      return
    end

    if components[entity:id()] then
      -- already applied
      return
    end

    local component = entity:create_component(Lifetime.ActiveBattle)
    local time = 0
    component.on_update_func = function()
      if entity:ignoring_negative_tile_effects() then
        time = 0
        return
      end

      if time % POISON_DRAIN_INTERVAL == 0 then
        entity:hit(HIT_PROPS)
      end
      time = time + 1
    end

    components[entity:id()] = component
  end

  custom_state.on_entity_leave_func = function(self, entity)
    local component = components[entity:id()]

    if not component then
      return
    end

    if entity:current_tile():state() == TileState.Poison then
      -- no need to remove component
      return
    end

    component:eject()
    components[entity:id()] = nil
  end

  custom_state.on_replace_func = function(self, tile)
    for id in pairs(components) do
      local entity = Field.get_entity(id)

      if not entity then
        components[id] = nil
        goto continue
      end

      if entity:current_tile() == tile then
        local component = components[id]
        component:eject()
        components[id] = nil
      end

      ::continue::
    end
  end
end
