local bn_assets = require("BattleNetwork.Assets")
local spell_texture = Resources.load_texture("metal_blade.png")
local spell_anim_path = _folder_path .. ("metal_blade.animation")
local spell_audio = bn_assets.load_audio("boomer.ogg")

---@param s string
local function starts_with(s, substr)
	return s:sub(1, #substr) == substr
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_SWING_HAND")
	action:override_animation_frames({ { 1, 2 }, { 2, 2 }, { 3, 2 }, { 4, 6 } })

	action.on_execute_func = function()
		local team = user:team()
		local facing = user:facing()

		-- create the boomerang spell
		local spell = Spell.new(team)
		spell:set_hit_props(HitProps.from_card(props, user:context()))
		spell:set_texture(spell_texture)

		local spell_anim = spell:animation()
		spell_anim:load(spell_anim_path)
		spell_anim:set_state("DEFAULT")
		spell_anim:set_playback(Playback.Loop)

		spell.on_spawn_func = function()
			Resources.play_audio(spell_audio)
		end

		spell:set_facing(facing)

		local direction = facing
		local next_turn_direction

		local start_y = user:current_tile():y()
		local middle_y = Field.height() // 2
		local return_y = middle_y - start_y + middle_y

		if start_y == middle_y then
			next_turn_direction = Direction.reverse(facing)
		elseif start_y < middle_y then
			next_turn_direction = Direction.Down
		else
			next_turn_direction = Direction.Up
		end

		spell.on_update_func = function()
			local current_tile = spell:current_tile()

			spell:attack_tile()

			if spell:is_moving() then
				return
			end

			-- see if we should return
			if direction == next_turn_direction and return_y == current_tile:y() and return_y ~= middle_y then
				direction = spell:facing_away()
			end

			local next_tile = spell:get_tile(direction, 1)

			if (not next_tile or next_tile:is_edge()) and direction ~= next_turn_direction and return_y ~= middle_y then
				next_tile = spell:get_tile(next_turn_direction, 1)
				direction = next_turn_direction
				next_turn_direction = spell:facing_away()
			end

			if not next_tile then
				spell:delete()
				return
			end

			spell:slide(next_tile, 6)
		end

		Field.spawn(spell, user:current_tile())

		user:set_counterable(true)
	end

	action:on_anim_frame(3, function()
		user:set_counterable(false)
	end)

	action.on_action_end_func = function()
		user:set_counterable(false)
	end

	return action
end
