function tile_state_init(custom_state)
    custom_state.on_entity_enter_func = function(self, entity)
        if not Character.from(entity) and not Obstacle.from(entity) then return end

        if not entity:hittable() or entity:ignoring_hole_tiles() then return end

        -- Wood characters are not harmed by brambles.
        if entity:element() == Element.Wood or entity:hittable() ~= true then return end

        entity:hit(HitProps.new(30, Hit.Flinch, Element.Sword))
    end
end
