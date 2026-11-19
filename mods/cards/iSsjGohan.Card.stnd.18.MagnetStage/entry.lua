---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local PANEL_CHANGE_SFX = bn_assets.load_audio("panel_change_indicate.ogg")
local PANEL_COMPLETE_SFX = bn_assets.load_audio("panel_change_finish.ogg")

---@param user Entity
function card_init(user)
	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())

	---@type Tile[]
	local tiles = {}


	local i = 0
	local step = action:create_step()
	local KEEP_FRAMES = 4
	local TOTAL = 16 * KEEP_FRAMES

	step.on_update_func = function()
		i = i + 1

		if math.floor(i / KEEP_FRAMES) % 2 == 0 then
			if i < TOTAL then
				-- update visual for flickering
				for _, tile in ipairs(tiles) do
					tile:set_visible_state(TileState.GohanMagnet)
				end
			else
				-- apply
				Resources.play_audio(PANEL_COMPLETE_SFX)
				step:complete_step()

				for _, tile in ipairs(tiles) do
					tile:set_state(TileState.GohanMagnet)
					tile:set_visible_state(nil)
				end
			end
		else
			-- clear visual for flickering
			for _, tile in ipairs(tiles) do
				tile:set_visible_state(nil)
			end
		end
	end

	action.on_execute_func = function()
		local SAMPLE_RATE = 44100
		Resources.play_audio(PANEL_CHANGE_SFX, AudioBehavior.LoopSection(0, SAMPLE_RATE / 60 * 4))
	end

	local first_x = 1
	local fourth_x = Field.width() - 2


	local first_y = 1
	local second_y = Field.height() - 2

	local test_tile_1 = Field.tile_at(first_x, first_y)
	local test_tile_2 = Field.tile_at(first_x, second_y)

	if (not test_tile_1 or not test_tile_1:is_walkable() or test_tile_1:is_edge()) or
		(not test_tile_2 or not test_tile_2:is_walkable() or test_tile_2:is_edge()) then
		for new_x = first_x + 1, Field.width() - 1 do
			local new_test_tile_1 = Field.tile_at(new_x, first_y)
			local new_test_tile_2 = Field.tile_at(new_x, second_y)

			if (new_test_tile_1 and new_test_tile_1:is_walkable() and not new_test_tile_1:is_edge()) and
				(new_test_tile_2 and new_test_tile_2:is_walkable() and not new_test_tile_2:is_edge()) then
				first_x = new_x
				break
			end
		end
	end


	local test_tile_3 = Field.tile_at(fourth_x, first_y)
	local test_tile_4 = Field.tile_at(fourth_x, second_y)


	if (not test_tile_3 or not test_tile_3:is_walkable() or test_tile_3:is_edge()) or
		(not test_tile_4 or not test_tile_4:is_walkable() or test_tile_4:is_edge()) then
		for new_x = fourth_x - 1, 0, -1 do
			local new_test_tile_3 = Field.tile_at(new_x, first_y)
			local new_test_tile_4 = Field.tile_at(new_x, second_y)

			if (new_test_tile_3 and new_test_tile_3:is_walkable() and not new_test_tile_3:is_edge()) and
				(new_test_tile_4 and new_test_tile_4:is_walkable() and not new_test_tile_4:is_edge()) then
				fourth_x = new_x
				break
			end
		end
	end

	local second_x = math.floor((Field.width() - 1) / 2)
	local third_x = math.ceil((Field.width() - 1) / 2)


	tiles[1] = Field.tile_at(first_x, first_y)
	tiles[2] = Field.tile_at(first_x, second_y)
	tiles[3] = Field.tile_at(second_x, first_y)
	tiles[4] = Field.tile_at(second_x, second_y)
	tiles[5] = Field.tile_at(third_x, first_y)
	tiles[6] = Field.tile_at(third_x, second_y)
	tiles[7] = Field.tile_at(fourth_x, first_y)
	tiles[8] = Field.tile_at(fourth_x, second_y)








	action.on_action_end_func = function()
		-- prevent the audio from looping forever
		Resources.play_audio(PANEL_CHANGE_SFX, AudioBehavior.EndLoop)
	end

	return action
end
