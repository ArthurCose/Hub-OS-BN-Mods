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

    local block_damage_prop = AuxProp.new()
        :require_hit_damage(Compare.GE, 10)
        :require_hit_flags_absent(Hit.PierceGuard)
        :decrease_hit_damage("DAMAGE * 0.75")
        :with_callback(function()
          entity:apply_status(Hit.Invincible, 90)
          entity:current_tile():set_state(TileState.Normal)
        end)
        :once()
    entity:add_aux_prop(block_damage_prop)

    local hurt_prop = AuxProp.new()
        :require_hit_damage(Compare.GE, 10)
        :require_hit_flags(Hit.PierceGuard)
        :increase_hit_damage("DAMAGE")
        :with_callback(function()
          entity:apply_status(Hit.Root, 150)
          entity:current_tile():set_state(TileState.Cracked)
        end)
        :once()
    entity:add_aux_prop(hurt_prop)

    tracked_auxprops[entity:id()] = { block_damage_prop, hurt_prop }
  end

  custom_state.on_entity_leave_func = function(self, entity)
    local aux_props = tracked_auxprops[entity:id()]

    if not aux_props then
      return
    end

    if entity:current_tile():state() == TileState.ShieldLDR then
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
