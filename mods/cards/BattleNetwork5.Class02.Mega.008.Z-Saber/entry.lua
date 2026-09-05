local bn_assets = require("BattleNetwork.Assets")

---@type SwordLib
local SwordLib = require("dev.konstinople.library.sword")

local sword = SwordLib.new_sword()
sword:set_default_blade_texture(bn_assets.load_texture("sword_blades.png"))
sword:set_default_blade_animation_path(bn_assets.fetch_animation_path("sword_blades.animation"))

local SLASH_TEXTURE = Resources.load_texture("sword_slashes.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")
local AUDIO = bn_assets.load_audio("z_saber.ogg")
local CONFIRM = bn_assets.load_audio("confirm_chime.ogg")

---@param user Entity
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_IDLE")

	action:override_animation_frames({ { 1, 2 } })

	local tile = user:get_tile(user:facing(), 1)

	local function spawn_cut(state, spawn_tile)
		if not spawn_tile then return end

		local function sonic_action()
			return sword:create_action(user, function()
				spawn_cut("SONIC", spawn_tile)
				Resources.play_audio(AUDIO)
			end)
		end

		local cut = Spell.new(user:team())
		cut:set_facing(user:facing())
		local hit_props = HitProps.from_card(props, user:context(), Drag.None)
		if state ~= "SONIC" then
			hit_props.flags = hit_props.flags & ~Hit.Flash
		end
		cut:set_hit_props(hit_props)
		cut:set_texture(SLASH_TEXTURE)

		local cut_anim = cut:animation()
		cut_anim:load(SLASH_ANIM_PATH)
		cut_anim:set_state(state)
		if state ~= "SONIC" then
			cut_anim:on_complete(function()
				cut:delete()
			end)
		else
			cut_anim:set_playback(Playback.Loop)
		end

		-- attack on the first frame
		cut.on_spawn_func = function()
			cut:attack_tile()
			if state == "LONG" then
				cut:attack_tile(cut:get_tile(cut:facing(), 1))
			elseif state == "WIDE" then
				cut:attack_tile(cut:get_tile(Direction.Up, 1))
				cut:attack_tile(cut:get_tile(Direction.Down, 1))
			elseif state == "BIG" then
				cut:attack_tile(cut:get_tile(cut:facing(), 1))
				cut:attack_tile(cut:get_tile(cut:facing(), 2))
			end
		end
		local inp = false
		local order = 0
		cut.on_update_func = function(self)
			if not inp and state == "BIG" then
				if (order ~= 2 and (user:input_has(Input.Pressed.Shoot) or user:input_has(Input.Pulsed.Shoot))) or order == 1 then
					order = 1
					if user:input_has(Input.Pressed.Left) or user:input_has(Input.Pulsed.Left) then
						Resources.play_audio(CONFIRM)
						user:queue_action(sonic_action())
						inp = true
					end
				elseif (order ~= 1 and (user:input_has(Input.Pressed.Left) or user:input_has(Input.Pulsed.Left))) or order == 2 then
					order = 2
					if user:input_has(Input.Pressed.Shoot) or user:input_has(Input.Pulsed.Shoot) then
						Resources.play_audio(CONFIRM)
						user:queue_action(sonic_action())
						inp = true
					end
				elseif user:input_has(Input.Pressed.Shoot) and user:input_has(Input.Pressed.Left) then
					Resources.play_audio(CONFIRM)
					user:queue_action(sonic_action())
					inp = true
				end
			end

			if state == "SONIC" then
				cut:attack_tile()
				cut:attack_tile(cut:get_tile(Direction.Up, 1))
				cut:attack_tile(cut:get_tile(Direction.Down, 1))

				if not cut:is_sliding() then
					if cut:current_tile():is_edge() then cut:delete() end
					cut:slide(cut:get_tile(cut:facing(), 1), 4)
				end
			end
		end
		-- spawn the cut
		Field.spawn(cut, spawn_tile)
	end

	if tile == nil then return action end
	action:set_lockout(ActionLockout.new_sequence()) --Sequence lockout required to use steps & avoid issues with idle		
		sword:create_action_step(action, function()
			spawn_cut("LONG", tile)
			Resources.play_audio(AUDIO)
		end)

		sword:create_action_step(action, function()
			spawn_cut("WIDE", tile)
			Resources.play_audio(AUDIO)
		end)

		sword:create_action_step(action, function()
			spawn_cut("BIG", tile)
			Resources.play_audio(AUDIO)
		end)
	return action
end