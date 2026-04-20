function card_mutate(player, index)
    local left_card = player:field_card(index - 1)

    if left_card and left_card.can_boost then
        -- update the left_card
        left_card.damage = left_card.damage + 20
        left_card.boosted_damage = left_card.boosted_damage + 20
        player:set_field_card(index - 1, left_card)

        -- remove attack+10
        player:remove_field_card(index)
    end
end

function card_init()
    return nil
end
