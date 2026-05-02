function card_init(user, props)
  if Player.from(user) ~= nil then
    user:boost_augment("BattleNetwork4.Bugs.PanelBug", 1)
  end

  props.package_id = "BattleNetwork6.Class01.Standard.052.DrillArm"

  return Action.from_card(user, props)
end
