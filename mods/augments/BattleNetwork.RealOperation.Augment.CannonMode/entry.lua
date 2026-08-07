function augment_init(augment)
	local owner = augment:owner()
	local turns_remaining = 2
	augment.normal_attack_func = function(self)
		local card_properties = CardProperties.from_package("BattleNetwork6.Class01.Standard.001")
		return Action.from_card(owner, card_properties);
	end

	local open_component = owner:create_component(Lifetime.CardSelectOpen)
	open_component.on_update_func = function()
		if turns_remaining == 0 then
			owner:boost_augment("BattleNetwork.RealOperation.Augment.CannonMode", -1)
		end

		turns_remaining = turns_remaining - 1
	end
end
