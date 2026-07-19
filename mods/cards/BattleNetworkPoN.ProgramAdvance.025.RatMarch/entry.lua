local bn_assets = require("BattleNetwork.Assets")
local spell_texture = "ratton_bomb.greyscaled.png"
local spell_anim_path = "ratton_bomb.animation"
local spell_palette_v1 = "ratton_bomb.palette.png"
local spell_audio = bn_assets.load_audio("kunai_spin.ogg") -- this is not the exact sound, but close enough for now
local repeats = 6
function card_init(user, props)
	local framedata = { { 1, 5 }, { 2, 5 }, { 3, 5 }, { 4, 5 }, { 5, 6 } }
	local timer = 0


	local repeataction = Action.new(user, "CHARACTER_IDLE")
	repeataction.on_execute_func = function()
		local repeat_comp = user:create_component(Lifetime.Scene)
		repeat_comp.on_update_func = function()
			timer = timer + 1
			if repeats > 0 then
				if timer == 1 then
					user:apply_status(Hit.Root, 30)
					local action = Action.new(user, "CHARACTER_THROW")

					action:override_animation_frames(framedata)
					action:set_lockout(ActionLockout.new_async(60))
					user:queue_action(action)
					action.on_animation_end_func = function()
						local team = user:team()
						local spell = Spell.new(team)
						local facing = user:facing()
						local user_id = user:id()
						local has_turned = false
						local has_hit = false

						spell:set_hit_props(HitProps.from_card(props, user:context()))
						spell:set_texture(spell_texture)
						spell:set_offset(0, 0)

						local spell_anim = spell:animation()
						spell_anim:load(spell_anim_path)
						spell_anim:set_state("0")
						spell_anim:set_playback(Playback.Loop)
						spell:set_palette(spell_palette_v1)
						spell.on_spawn_func = function()
							Resources.play_audio(spell_audio)
						end

						spell:set_facing(facing)

						local direction = facing
						local dest = spell:get_tile(direction, 1)
						local start_tile = user:get_tile(direction, 1)
						-- set all movement flags to false
						local holecheck = false
						local timer = 0

						spell.on_update_func = function(self)
							timer = timer + 1
							self:attack_tile()
							dest = self:get_tile(direction, 1)

							local slidetime = 10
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
							local tile = self:current_tile()
							--check if the ratton can actually go to the next tile without falling in a hole
							if not tile.is_walkable then
								holecheck = true
							end

							if not has_hit then
								if not has_turned then
									--lifted from Ratty code by Dawn
									if #Field.find_characters(same_column_query) > 0 then
										-- While I could write a sorting check for every character it finds in this list to determine who to turn towards
										-- In the case of multiple found characters, for now it's faster and easier to assume 1 player is the target and
										-- Target the first entry in the list.
										local target = Field.find_characters(same_column_query)[1]
										-- If the Y is less, they're above you. If it's more, they're below you.
										if target:current_tile():y() < tile:y() then
											direction = Direction.Up
										else
											direction = Direction.Down
										end

										-- Change direction and thus destination.
										dest = self:get_tile(direction, 1)

										-- Set has_turned so that we don't do this again. If warp step is ever added it could confuse the rattons.
										has_turned = true
									end
								end
							end
							--delete yourself if you go somewhere invalid
							if not self.is_moving(self) then
								if holecheck or self:current_tile():is_edge() then
									self:erase()
								end
								self:slide(dest, slidetime)
							end

							if has_hit then
								Field.spawn(Explosion.new(), spell:current_tile())
								self:erase()
							end
						end
						spell.on_collision_func = function(self, other)
							has_hit = true
						end

						if start_tile ~= nil then
							Field.spawn(spell, start_tile)
						end
					end
					repeats = repeats - 1
				end
				if timer >= 30 then
					timer = 0
				end
			end
			if repeats <= 0 then
				repeat_comp.on_update_func = nil
				repeat_comp:eject()
			end
		end
	end
	return repeataction
end
