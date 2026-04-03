function card_mutate(user, index)
  if Player.from(user) == nil then return end

  user:boost_augment("BattleNetwork4.Bugs.BattleHPBug", 3)
end

function card_init(actor, props)
  props.package_id = "BattleNetwork4.Class05.Dark.008.Recovery"
    local action = Action.from_card(user, props)

    local amount = math.floor(user:max_health() / 4)

    user:boost_max_health(-amount)

  return Action.from_card(actor, props)
end
