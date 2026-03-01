---@param custom_state CustomTileState
function tile_state_init(custom_state)
  local tracked_auxprops = {}

  custom_state.on_entity_enter_func = function(self, entity)
    if not Character.from(entity) and not Obstacle.from(entity) then
      return
    end

    if tracked_auxprops[entity:id()] then
      -- already applied
      return
    end
	
    local blind_prop = AuxProp.new()
      :require_negative_tile_interaction()
      :apply_status(Hit.Blind, 75)
    entity:add_aux_prop(blind_prop)

    local no_flash_prop = AuxProp.new()
      :require_negative_tile_interaction()
      :remove_status(Hit.Flash)
    entity:add_aux_prop(no_flash_prop)

    local drain_aux_prop = AuxProp.new()
      :require_hit_flags(Hit.Drain)
      :increase_hit_damage("clamp(DAMAGE*0.25, 1, DAMAGE)")
    entity:add_aux_prop(drain_aux_prop)

    local invis_prop = AuxProp.new()
      :require_hit_flags(Hit.PierceInvis)
      :require_hit_flags_absent(Hit.Drain)
      :increase_hit_damage("clamp(DAMAGE*0.25, 1, DAMAGE)")
    entity:add_aux_prop(invis_prop)
	
    tracked_auxprops[entity:id()] = { blind_prop, no_flash_prop, drain_aux_prop, invis_prop}
  end

  custom_state.on_entity_leave_func = function(self, entity)
    local aux_props = tracked_auxprops[entity:id()]

    if not aux_props then
      return
    end

    if entity:current_tile():state() == TileState.Eclipse then return end

    for _, aux_prop in ipairs(aux_props) do
      entity:remove_aux_prop(aux_prop)
    end

    tracked_auxprops[entity:id()] = nil
  end

  custom_state.on_replace_func = function(self, tile)
    for id in pairs(tracked_auxprops) do
      local entity = Field.get_entity(id)

      if not entity then
        tracked_auxprops[id] = nil
        goto continue
      end

      if entity:current_tile() == tile then
        local aux_props = tracked_auxprops[id]

        for _, aux_prop in ipairs(aux_props) do
          entity:remove_aux_prop(aux_prop)
        end

        tracked_auxprops[entity:id()] = nil
      end

      ::continue::
    end
  end
end
