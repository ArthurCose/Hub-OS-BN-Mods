local bn_assets = require("BattleNetwork.Assets")
local spell_texture = "AquaWhirl.png"
local spell_anim_path = "AquaWhirl.animation"
local spell_audio = bn_assets.load_audio("aqua_stream.ogg") -- this is not the exact sound, but close enough for now

function card_init(user, props)
	local action = Action.new(user, "CHARACTER_SWING_HAND")
	action:set_lockout(ActionLockout.new_async(20))

	action.on_execute_func = function()
		local team = user:team()
		local spell = Spell.new(team)
		local facing = user:facing()
		local user_id = user:id()


		spell:set_hit_props(HitProps.from_card(props, user:context()))
		spell:set_texture(spell_texture)

		local spell_anim = spell:animation()
		spell_anim:load(spell_anim_path)
		spell_anim:set_state("ATTACK")
		spell_anim:set_playback(Playback.Loop)

		spell.on_spawn_func = function()
			Resources.play_audio(spell_audio)
		end

		spell:set_facing(facing)

		local direction = facing

		local start_tile = user:get_tile(direction, 1)
		-- set all movement flags to false
		local hit_bottom_edge = false
		local hit_enemy_column = false
		local hit_top_edge = false
		local hit_start_column = false
		local tiles_moved_x = 0
		local tiles_moved_y = 0
		local tiles_moved_endstep_x = 0
		local tiles_moved_endstep_y = 0
		local true_endstep_y = 0 -- this is how many tiles we need to move vertically to get back to the starting point
		local was_y_clamped = false
		-- Speed of the whirl
		local slide_time = 18
		spell.on_update_func = function(self)
			local same_column_query = function(character)
				if team ~= Team.Other then
					if character:team() == spell:team() then return false end
					if character:current_tile():x() ~= spell:current_tile():x() then return false end
					if character:current_tile():y() == spell:current_tile():y() then return false end
					return true
				else
					if character:id() == user_id then return false end
					if character:current_tile():x() ~= spell:current_tile():x() then return false end
					if character:current_tile():y() == spell:current_tile():y() then return false end
					return true
				end
			end
			local target = Field.find_characters(same_column_query)[1]
			local tile = self:current_tile()
			if #Field.find_characters(same_column_query) > 0 then
				-- [lifted directly from Glade's ratty virus]
				-- While I could write a sorting check for every character it finds in this list to determine who to turn towards
				-- In the case of multiple found characters, for now it's faster and easier to assume 1 player is the target and
				-- Target the first entry in the list.
				-- If the Y is less, they're above you. If it's more, they're below you.
			end

			self:attack_tile()

			if not tile:is_walkable() then
				if tile:state() ~= TileState.Sea and tile:can_set_state(TileState.Sea) then
					tile:set_state(TileState.Sea)
				end
				self:delete()
				return
			end

			if not self:is_sliding() then
				-- go DOWN first. if you've already done this, skip it. the first two movement steps keep track of how many tiles we've moved
				-- so that we can use that info later to come back
				if not hit_bottom_edge then
					local next_tile = tile:get_tile(Direction.Down, 1)
					-- if we hit the y limit we track that and move onto the next step
					if tiles_moved_y >= 3 then
						hit_bottom_edge = true
						was_y_clamped = true
						next_tile = tile:get_tile(direction, 1)
					end
					if next_tile == nil or next_tile:is_edge() then
						hit_bottom_edge = true
						-- this is here so we don't go off the map
						next_tile = tile:get_tile(direction, 1)
					end
					self:slide(next_tile, slide_time)
					tiles_moved_y = tiles_moved_y + 1
				else
					--since we're already done with tiles_moved_y, let's calculate how many tiles we'd need to move downwards later
					-- make sure to take into account edge tiles
					-- we skip this if y was clamped and use an alternate equation
					if was_y_clamped == false then
						true_endstep_y = Field.height() - tiles_moved_y - 2
					end
					if was_y_clamped == true then
						true_endstep_y = start_tile:y() - 1
					end
					-- go FORWARD until you hit a column with an enemy in it. if you've already done this, skip it

					if not hit_enemy_column then
						-- only go forward if we haven't detected something in the same column
						if target == nil then
							local next_tile = tile:get_tile(direction, 1)
							self:slide(next_tile, slide_time)
							tiles_moved_x = tiles_moved_x + 1
						end

						-- now go up when target is detected
						if target ~= nil then
							if target:current_tile():y() < tile:y() then
								hit_enemy_column = true
								local next_tile = tile:get_tile(Direction.Up, 1)
								self:slide(next_tile, slide_time)
							end
						end
					else
						--  if you haven't hit the top, keep going up
						if not hit_top_edge then
							local next_tile = tile:get_tile(Direction.Up, 1)
							if next_tile == nil or next_tile:is_edge() then
								hit_top_edge = true
								next_tile = tile:get_tile(user:facing_away(), 1)
								self:slide(next_tile, slide_time)
							else
								self:slide(next_tile, slide_time)
							end
						else
							-- we go back to the start_tile, using the information of how many tiles we've moved.
							if not hit_start_column then
								if tiles_moved_endstep_x < tiles_moved_x then
									local next_tile = tile:get_tile(user:facing_away(), 1)
									self:slide(next_tile, slide_time)
									tiles_moved_endstep_x = tiles_moved_endstep_x + 1
								else
									-- none of this works
									if tiles_moved_endstep_y < true_endstep_y then
										local next_tile = tile:get_tile(Direction.Down, 1)
										self:slide(next_tile, slide_time)
										tiles_moved_endstep_y = tiles_moved_endstep_y + 1
									else
										self:delete()
									end
								end
							end
						end
					end
				end
			end
		end

		spell.on_collision_func = function(self, other)
			local tile = self:current_tile()
			if tile:state() ~= TileState.Sea and tile:can_set_state(TileState.Sea) then
				tile:set_state(TileState.Sea)
			end
			local hit_fx = bn_assets.HitParticle.new("AQUA", math.random(-10, 10),
				math.random(-10, 10) - other:height() / 2)
			Field.spawn(hit_fx, other:current_tile())
		end


		if start_tile ~= nil then
			Field.spawn(spell, start_tile)
		end
	end

	return action
end
