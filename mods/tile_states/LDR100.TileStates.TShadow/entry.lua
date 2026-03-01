local DRAIN_INTERVAL = 8 -- copied from poison, uncertain of accuracy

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

    local healcut_prop = AuxProp.new()
        :require_card_recover(Compare.GT, 0)
        :require_action(ActionType.Card)
        :intercept_action(function(action)
          local heal = math.floor(action:copy_card_properties().recover * 0.25)
          --create_artifact(entity)
          entity:set_health(entity:health() - heal)
          return action
        end)
    entity:add_aux_prop(healcut_prop)

    local card_aux_prop = AuxProp.new()
        :require_card_element(Element.Cursor)
        :increase_card_damage(30)
        :with_callback(function()
			  entity:current_tile():set_state(TileState.Normal)
        end)
    entity:add_aux_prop(card_aux_prop)

    local drain_aux_prop = AuxProp.new()
        :require_interval(DRAIN_INTERVAL)
        :require_negative_tile_interaction()
        :drain_health(5)
    entity:add_aux_prop(drain_aux_prop)

    tracked_auxprops[entity:id()] = {
      healcut_prop,
      card_aux_prop,
      drain_aux_prop,
    }
  end

  custom_state.on_entity_leave_func = function(self, entity)
    local aux_props = tracked_auxprops[entity:id()]

    if not aux_props then
      return
    end

    if entity:current_tile():state() == TileState.TShadow then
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

  custom_state.on_entity_stop_func = function(self, entity)
    -- Do not process if entity is deleted or slated for erasure.
    if entity:deleted() or entity:will_erase_eof() then return end

    -- Do not process if entity is deleted or slated for easure.
    if entity:ignoring_negative_tile_effects() then return end

    -- Do not affect spells or obstacles.
    if Spell.from(entity) ~= nil or Obstacle.from(entity) ~= nil then return end

    entity:apply_status(Hit.Root, 5)
  end
end