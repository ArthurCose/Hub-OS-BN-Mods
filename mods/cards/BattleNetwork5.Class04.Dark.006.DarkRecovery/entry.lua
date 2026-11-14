function card_init(user, props)
  props.package_id = "BattleNetwork6.RecoveryBase"

  local action = Action.from_card(user, props) --[[@as Action]]

  action:on_execute(function()
    local amount = math.floor(user:max_health() / 4)
    user:boost_max_health(-amount)

    if Player.from(user) == nil then return end
    user:boost_augment("BattleNetwork4.Bugs.BattleHPBug", 3)
  end)

  return action
end
