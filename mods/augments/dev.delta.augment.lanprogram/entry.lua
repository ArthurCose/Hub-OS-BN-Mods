function augment_init(augment)
	local player = augment:owner()

	local list = Field.find_characters(function(character)
		if Living.from(character) == nil then return false end
		if character:deleted() or character:will_erase_eof() then return false end
		if character:is_team(player:team()) then return false end
		if character:current_tile() == nil then return false end

		return true
	end)

    local lan_component = player:create_component(Lifetime.CardSelectOpen)

    local card_list = {
        { range =  4, id = "BattleNetwork6.Class01.Standard.001" },
        { range =  6, id = "BattleNetwork6.Class01.Standard.004" },
        { range =  9, id = "BattleNetwork6.Class01.Standard.005" },
        { range = 13, id = "BattleNetwork6.Class01.Standard.058" },
		{ range = 17, id = "BattleNetwork6.Class01.Standard.070" },
	    { range = 19, id = "BattleNetwork6.Class01.Standard.071" },
        { range = 20, id = "BattleNetwork6.Class01.Standard.177" },
        { range = 22, id = "BattleNetwork6.Class01.Standard.088" },
        { range = 26, id = "BattleNetwork6.Class01.Standard.156" },		
        { range = 28, id = "BattleNetwork6.Class01.Standard.196" }

    }

    local function get_random_card()
        local number = math.random(1, 28)
        local card;
        local range;
        for index, value in ipairs(card_list) do
		       range = value.range
            if number <= range then
                card = value.id
                break
            end
        end
        return card
    end

    lan_component.on_update_func = function(self)
        for i = 1, 2 do
            player:set_fixed_card(CardProperties.from_package(get_random_card(), "*"), i)
        end
    end
end