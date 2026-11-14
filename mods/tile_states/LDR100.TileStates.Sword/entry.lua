---@param custom_state CustomTileState
function tile_state_init(custom_state)
  local tracked_auxprops = {}
  local chain = 0

  custom_state.on_entity_enter_func = function(self, entity)
    if not Character.from(entity) and not Obstacle.from(entity) then
      return
    end

    if tracked_auxprops[entity:id()] then
      -- already applied
      return
    end

    local card_boost_prop = AuxProp.new()
        :require_card_damage(Compare.GE, 1)
        :increase_card_multiplier(0.3)
        :with_callback(function()
          entity:current_tile():set_state(TileState.Normal)
        end)
    entity:add_aux_prop(card_boost_prop)

    local hit_para_prop = AuxProp.new()
        :require_hit_damage(Compare.GE, 10)
        :with_callback(function()
          entity:apply_status(Hit.Paralyze, 90)
          entity:remove_status(Hit.Flash)
          if chain == 0 then chain = 1 end
        end)
    entity:add_aux_prop(hit_para_prop)

    local hit_dmg_prop = AuxProp.new()
        :require_hit_damage(Compare.GE, 10)
        :increase_hit_damage("DAMAGE * 0.3")
    entity:add_aux_prop(hit_dmg_prop)

    tracked_auxprops[entity:id()] = { card_boost_prop, hit_para_prop, hit_dmg_prop }
  end

  custom_state.on_update_func = function(self, tile)
    if chain >= 1 then
      chain = chain + 1
      if chain >= 75 then
        tile:set_state(TileState.Normal)
      end
    end
  end

  custom_state.on_entity_leave_func = function(self, entity)
    local aux_props = tracked_auxprops[entity:id()]

    if not aux_props then
      return
    end

    if entity:current_tile():state() == TileState.SwordLDR then
      -- no need to remove aux props
      return
    end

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
