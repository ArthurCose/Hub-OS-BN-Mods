---@type BattleNetwork6.Libraries.PanelGrab
local PanelGrabLib = require("BattleNetwork6.Libraries.PanelGrab")

---@param user Entity
local function resolve_grab_col(user)
	local team = user:team()
	local x = user:current_tile():x()

	-- resolve forward offset
	local test_offset = 1

	if user:facing() == Direction.Left then
		test_offset = -1
	end

	-- see if we're dealing with an unusual field
	local total_team_panels = 0
	local total_panels = 0

	Field.find_tiles(function(tile)
		if tile:team() == team then
			total_team_panels = total_team_panels + 1
		end

		total_panels = total_panels + 1

		return false
	end)

	if total_team_panels == 0 or total_team_panels == total_panels then
		-- all panels are claimed, giving up
		return
	end

	-- regular search
	local found_opponent_panels = false

	-- find opponent panels ahead of us
	while not found_opponent_panels do
		x = x + test_offset

		for y = 0, Field.height() - 1 do
			local tile = Field.tile_at(x, y)

			if not tile then
				-- reached out of bounds, give up
				return
			end

			if tile:team() ~= team and not tile:is_edge() then
				found_opponent_panels = true
				break
			end
		end
	end

	-- rewind to find area we've fully claimed, in case we're surrounded by opponent tiles
	while true do
		x = x - test_offset

		local has_opponent_panels = false

		for y = 0, Field.height() - 1 do
			local tile = Field.tile_at(x, y)

			if not tile then
				-- reached out of bounds, give up
				return
			end

			if tile:team() ~= team and not tile:is_edge() then
				has_opponent_panels = true
				break
			end
		end

		if not has_opponent_panels then
			-- no opponent panels in the column!
			break
		end
	end

	-- step forward once to get out of the area fully claimed by us
	return x + test_offset
end

---@param user Entity
function card_init(user)
	local action = Action.new(user, "CHARACTER_IDLE")
	action:override_animation_frames({ { 1, 1 } })
	action:set_lockout(ActionLockout.new_sequence())

	local i = 0
	local step = action:create_step()
	step.on_update_func = function()
		i = i + 1

		if i == 60 then
			step:complete_step()
		end
	end

	action.on_execute_func = function()
		local team = user:team()
		---@type PanelGrabOptions
		local options = {}
		local direction = user:facing()

		local x = resolve_grab_col(user)

		if not x then
			-- fallback, nonclaiming attack directly ahead
			x = user:current_tile():x()

			if user:facing() == Direction.Left then
				x = x - 1
			else
				x = x + 1
			end

			options.claim = false
		end

		-- spawn panel grab at every tile in the column
		for y = 0, Field.height() - 1 do
			local tile = Field.tile_at(x, y)

			if tile and not tile:is_edge() then
				local spell = PanelGrabLib.create_spell(team, direction, options)
				Field.spawn(spell, tile)
			end
		end
	end

	return action
end
