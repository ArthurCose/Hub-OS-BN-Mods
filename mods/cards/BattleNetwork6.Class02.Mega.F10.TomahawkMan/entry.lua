---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("navi_tomahawk.png")
local NAVI_ANIM_PATH = _folder_path .. ("navi_tomahawk.animation")

local SLASH_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SLASH_ANIMATION_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")
local SLASH_SFX = bn_assets.load_audio("thawk_swing.ogg")
local APPEAR_SFX = bn_assets.load_audio("appear.ogg")

---@param center Tile?
local function attack_column(spell, center)
	if not center then
		return
	end

	spell:attack_tiles({
		center,
		center:get_tile(Direction.Up, 1),
		center:get_tile(Direction.Down, 1),
	})
end

local function spawn_slash(team, facing, hit_props, tile)
	local spell = Spell.new(team)
	spell:set_facing(facing)
	spell:set_texture(SLASH_TEXTURE)
	spell:set_hit_props(hit_props)

	local spell_anim = spell:animation()
	spell_anim:load(SLASH_ANIMATION_PATH)
	spell_anim:set_state("TOMAHAWK_SWING")
	spell_anim:set_playback(Playback.Once)
	spell_anim:on_complete(function()
		spell:delete()
	end)

	spell.on_spawn_func = function()
		attack_column(spell, spell:current_tile())
		attack_column(spell, spell:get_tile(spell:facing(), 1))
		Field.shake(5, 30)
	end

	Field.spawn(spell, tile)
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())

	action.on_execute_func = function()
		local previously_visible = user:sprite():visible()

		-- create navi
		local navi = Artifact.new(user:team())
		navi:set_facing(user:facing())
		navi:set_texture(NAVI_TEXTURE)

		local navi_animation = navi:animation()
		navi_animation:load(NAVI_ANIM_PATH)
		navi:hide()

		Field.spawn(navi, user:current_tile())

		-- action steps
		ChipNaviLib.create_exit_step(action, user)

		ChipNaviLib.create_delay_step(action, 29)

		local appear_sfx_step = action:create_step()
		appear_sfx_step.on_update_func = function()
			Resources.play_audio(APPEAR_SFX)
			appear_sfx_step:complete_step()
		end

		ChipNaviLib.create_enter_step(action, navi)

		local attack_step = action:create_step()
		attack_step.on_update_func = function()
			-- we want the on_update_func for this step to run once
			-- other callbacks will handle updating + ending the step
			attack_step.on_update_func = nil

			if not navi:current_tile():is_walkable() then
				-- fail if navi is on a hole tile
				ChipNaviLib.swap_in(user, navi, function()
					action:end_action()
				end)

				return
			end

			navi_animation:set_state("CHARACTER_IDLE")

			navi_animation:on_complete(function()
				navi_animation:set_state("PREPARE_SWING")
				navi_animation:set_playback(Playback.Loop)

				navi_animation:on_frame(8, function()
					navi_animation:set_state("TOMAHAWK_SWING")
					navi_animation:on_frame(3, function()
						Resources.play_audio(SLASH_SFX)

						attack_step:complete_step()

						local tile = user:get_tile(user:facing(), 1)

						if tile then
							local hit_props = HitProps.from_card(props, user:context())
							spawn_slash(user:team(), user:facing(), hit_props, tile)
						end
					end)
				end)
			end)
		end

		-- delay before disappearing
		local end_delay_step = action:create_step()
		local end_timer = 60
		end_delay_step.on_update_func = function()
			end_timer = end_timer - 1

			if end_timer <= 0 then
				end_delay_step:complete_step()
			end
		end

		ChipNaviLib.create_exit_step(action, navi)
		ChipNaviLib.create_enter_step(action, user)

		-- cleanup
		action:on_end(function()
			user:sprite():set_visible(previously_visible)
			navi:erase()
		end)
	end

	return action
end
