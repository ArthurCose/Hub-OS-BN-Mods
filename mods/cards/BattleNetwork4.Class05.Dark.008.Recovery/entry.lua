function card_mutate(user, index)
    if Player.from(user) == nil then return end

    user:boost_augment("BattleNetwork4.Bugs.BattleHPBug", 3)
end

function card_init(user, props)
    props.package_id = "BattleNetwork6.RecoveryBase"
    local action = Action.from_card(user, props)

    local amount = math.floor(user:max_health() / 4)

    user:boost_max_health(-amount)

    return action
end
