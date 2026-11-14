local DRAIN_INTERVAL = 12 -- copied from poison, uncertain of accuracy
local HIT_PROPS = HitProps.new(
  5,
  Hit.Drain | Hit.NoCounter | Hit.PierceInvis | Hit.RetainIntangible,
  Element.None
)

---@param custom_state CustomTileState
function tile_state_init(custom_state)
  local components = {}
  local tracked_auxprops = {}

  custom_state.on_entity_enter_func = function(self, entity)
    if not Character.from(entity) and not Obstacle.from(entity) then
      return
    end

    if tracked_auxprops[entity:id()] then
      -- already applied
      return
    end

    if components[entity:id()] then
      -- already applied
      return
    end

    local card_aux_prop = AuxProp.new()
        :require_card_element(Element.Cursor)
        :require_card_damage(Compare.GE, 1)
        :require_card_hit_flags_absent(Hit.PoisonLDR)
        :intercept_card(function(card)
          card.hit_flags = card.hit_flags & ~Hit.mutual_exclusions_for(Hit.PoisonLDR) | Hit.PoisonLDR
          return card
        end)
    entity:add_aux_prop(card_aux_prop)

    tracked_auxprops[entity:id()] = {
      card_aux_prop,
    }

    local component = entity:create_component(Lifetime.ActiveBattle)
    local time = 0
    component.on_update_func = function()
      if entity:ignoring_negative_tile_effects() then
        time = 0
        return
      end

      if time % DRAIN_INTERVAL == 0 then
        entity:hit(HIT_PROPS)
      end
      time = time + 1
    end

    components[entity:id()] = component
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

    local component = components[entity:id()]

    if not component then
      return
    end

    if entity:current_tile():state() == TileState.TShadow then
      -- no need to remove component
      return
    end

    component:eject()
    components[entity:id()] = nil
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
