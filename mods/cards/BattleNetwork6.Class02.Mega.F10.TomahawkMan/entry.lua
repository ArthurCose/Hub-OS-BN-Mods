---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("navi_tomahawk.png")
local NAVI_ANIM_PATH = _folder_path .. ("navi_tomahawk.animation")

local SLASH_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SLASH_ANIMATION_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")
local SLASH_SFX = bn_assets.load_audio("thawk_swing.ogg")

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
	return ChipNaviLib.create_action(user, function(action, navi)
		-- decorate navi
		navi:set_texture(NAVI_TEXTURE)

		local navi_animation = navi:animation()
		navi_animation:load(NAVI_ANIM_PATH)

		-- hole panel check
		if not navi:current_tile():is_walkable() then
			return
		end

		-- add steps

		local attack_step = action:create_step()
		attack_step.on_update_func = function()
			-- we want the on_update_func for this step to run once
			-- other callbacks will handle updating + ending the step
			attack_step.on_update_func = nil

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
	end)
end
