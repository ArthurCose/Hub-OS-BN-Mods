function card_init(user, props)
	props.package_id = "BattleNetwork6.Class01.Standard.029.Thunder"

	if Player.from(user) ~= nil then user:boost_augment("BattleNetwork6.Bugs.CustomHPBug", 1) end

	return Action.from_card(user, props)
end
