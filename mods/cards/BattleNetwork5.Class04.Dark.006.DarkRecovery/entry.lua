function card_init(user, props)
  props.package_id = "BattleNetwork4.Class05.Dark.008.Recovery"

  if Player.from(user) ~= nil then user:boost_augment("BattleNetwork4.Bugs.BattleHPBug", 3) end

  local amount = math.floor(user:max_health() / 4)
  user:boost_max_health(-amount)

  return Action.from_card(user, props)
end
