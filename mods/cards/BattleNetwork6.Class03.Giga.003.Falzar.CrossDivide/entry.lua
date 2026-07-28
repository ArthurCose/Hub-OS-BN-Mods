---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("navi_colonel.png")
local NAVI_ANIM_PATH = _folder_path .. ("navi_colonel.animation")

local SLASH_TEXTURE = bn_assets.load_texture("colonel_slashes.png")
local SLASH_ANIMATION_PATH = bn_assets.fetch_animation_path("colonel_slashes.animation")
local SLASH_SFX = bn_assets.load_audio("cross_slash.ogg")
local APPEAR_AUDIO = bn_assets.load_audio("appear.ogg")


---@param team Team
---@param facing Direction
---@param hit_props HitProps
---@param tile Tile
---@param state string
---@param attack_direction Direction
local function spawn_slash(team, facing, hit_props, tile, state, attack_direction)
	local spell = Spell.new(team)
	spell:set_facing(facing)
	spell:set_texture(SLASH_TEXTURE)

	local spell_anim = spell:animation()
	spell_anim:load(SLASH_ANIMATION_PATH)
	spell_anim:set_state(state)
	spell_anim:set_playback(Playback.Once)
	spell:set_hit_props(hit_props)

	spell_anim:on_complete(function()
		spell:delete()
	end)

	spell.on_spawn_func = function()
		spell:attack_tile()

		local back_tile = spell:get_tile(attack_direction, -1)
		if back_tile then
			spell:attack_tile(back_tile)
		end

		local forward_tile = spell:get_tile(attack_direction, 1)
		if forward_tile then
			spell:attack_tile(forward_tile)
		end
	end

	Field.spawn(spell, tile)
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())
	action:create_step()

	local end_timer = 60
	local end_timer_started = false
	local previously_visible


	---@type Entity
	local navi
	---@type Animation
	local navi_animation

	action.on_execute_func = function(self, user)
		previously_visible = user:sprite():visible()

		-- Setup the navi's sprite and animation.
		-- Done separately from the actual state and texture assignments for a reason.
		-- We need this to be accessible by other local functions down below.
		navi = Artifact.new(user:team())

		local navi_sprite = navi:sprite()

		local spawn_tile = user:current_tile()

		navi:set_facing(user:facing())
		navi_sprite:set_texture(NAVI_TEXTURE)
		navi_animation = navi:animation()
		navi_animation:load(NAVI_ANIM_PATH)
		navi:hide()

		ChipNaviLib.swap_in(navi, user, function()
			Resources.play_audio(APPEAR_AUDIO)

			if not navi:current_tile():is_walkable() then
				-- fail if navi is on a hole tile
				ChipNaviLib.swap_in(user, navi, function()
					action:end_action()
				end)

				return
			end

			navi_animation:set_state("CHARACTER_IDLE")

			navi_animation:on_complete(function()
				navi_animation:set_state("CHARACTER_SWING_HILT_START")
				navi_animation:set_playback(Playback.Loop)

				navi_animation:on_frame(4, function()
					navi_animation:set_state("CHARACTER_SWING_HILT_LONG")
					navi_animation:on_frame(3, function()
						end_timer_started = true

						Resources.play_audio(SLASH_SFX)
						Field.shake(5, 30)


						local team = user:team()
						local facing = user:facing()
						local user_tile = user:current_tile()
						local user_x = user_tile:x()
						local user_y = user_tile:y()

						local enemies = Field.find_nearest_characters(user, function(character)
							if character:is_team(user) or not character:hittable() then
								return false
							end

							local tile = character:current_tile()

							if tile:y() ~= user_y then
								return false
							end

							if facing == Direction.Left then
								return tile:x() < user_x
							else
								return tile:x() > user_x
							end
						end)

						local tile


						if #enemies > 0 then
							tile = enemies[1]:current_tile()
						else
							tile = user:get_tile(facing, 3)
						end

						if tile then
							local hit_props = HitProps.from_card(props, user:context())

							spawn_slash(team, facing, hit_props, tile, "SLASH_DOWN_RIGHT", Direction.DownRight)
							spawn_slash(team, facing, hit_props, tile, "SLASH_UP_RIGHT", Direction.UpRight)
						end
					end)
				end)
			end)
		end)

		Field.spawn(navi, spawn_tile)
	end

	action.on_action_end_func = function()
		if previously_visible ~= nil then
			user:sprite():set_visible(previously_visible)
		end

		if navi and not navi:deleted() then
			navi:erase()
		end
	end

	action.on_update_func = function()
		if not end_timer_started then
			return
		end
		end_timer = end_timer - 1

		if end_timer == 0 then
			ChipNaviLib.swap_in(user, navi, function()
				action:end_action()
			end)
		end
	end

	return action
end
