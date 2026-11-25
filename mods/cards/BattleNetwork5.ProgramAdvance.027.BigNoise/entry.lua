---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("navi_shademan.png")
local NAVI_ANIM_PATH = _folder_path .. ("navi_shademan.animation")

local NOISE_CRUSH_TEXTURE = Resources.load_texture("navi_shademan.png")
local NOISE_CRUSH_ANIMATION_PATH = _folder_path .. ("navi_shademan.animation")
local NOISE_SFX = bn_assets.load_audio("elecpulse.ogg")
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

local function attack_center(spell, center)
	if not center then
		return
	end

	spell:attack_tiles({
		center,
	})
end

---@param state string
local function spawn_noise_crush(team, facing, hit_props, tile)
	if not tile then
		return
	end

	local spell = Spell.new(team)
	spell:set_facing(facing)
	spell:set_texture(NOISE_CRUSH_TEXTURE)
	spell:set_hit_props(hit_props)

	local spell_anim = spell:animation()
	spell_anim:load(NOISE_CRUSH_ANIMATION_PATH)
	spell_anim:set_state("BIG_NOISE")
	spell_anim:set_playback(Playback.Loop)
	spell_anim:on_complete(function()
		spell:delete()
	end)

	spell.on_spawn_func = function()
		attack_center(spell, spell:current_tile())
		attack_column(spell, spell:get_tile(spell:facing(), 1))
		attack_column(spell, spell:get_tile(spell:facing(), 2))
		attack_column(spell, spell:get_tile(spell:facing(), 3))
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

        local animate_step = action:create_step()

		local wait_step = action:create_step()

        animate_step.on_update_func = function()
            animate_step:complete_step()

            navi_animation:set_state("IDLE")
            navi_animation:on_frame(2, function()
		        navi_animation:set_state("WING_OPEN")
		        navi_animation:set_playback(Playback.Once)

		        navi_animation:on_complete(function()
			        navi_animation:set_state("WING_LOOP")
			        navi_animation:on_frame(6, function()
					   wait_step:complete_step()
					   navi_animation:on_frame(11, function()
						  navi_animation:set_state("WING_CLOSE")
					   end)
			        end)
		        end)
            end)
        end

        local attack_step = action:create_step()
        attack_step.on_update_func = function()
			attack_step:complete_step()
				local hit_props = HitProps.from_card(props, user:context())
				local tile = user:get_tile(user:facing(), 1)

			    spawn_noise_crush(user:team(), user:facing(), hit_props, tile)
			    Resources.play_audio(NOISE_SFX)
        end

		-- delay before disappearing
		local end_delay_step = action:create_step()
		local end_timer = 60
		end_delay_step.on_update_func = function()
			end_timer = end_timer - 1

			if end_timer <= 0 then
				end_delay_step:complete_step()
				navi_animation:set_state("WARP_OUT")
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
