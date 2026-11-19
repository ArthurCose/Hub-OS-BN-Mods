---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("navi_blizzardman.png")
local NAVI_ANIM_PATH = _folder_path .. "navi_blizzardman.animation"

local TEXTURE = bn_assets.load_texture("BlizzBall.png")
local TEXTURE_ANIM = bn_assets.fetch_animation_path("BlizzBall.animation")

local LAUNCH_AUDIO = Resources.load_audio("blizzardman_kick.ogg")
local ABSORB_AUDIO = bn_assets.load_audio("trash_chute.ogg")
local APPEAR_AUDIO = bn_assets.load_audio("appear.ogg")


---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())
	action:create_step()

	local end_timer = 6 * (Field.width() + 2)
	local end_timer_started = false
	local previously_visible


	local function attempt_blizzard_ball(tile)
		if not tile then return end

		local blizzard_ball = Spell.new(user:team())

		local base_damage = props.damage
		local multiplier = 1

		local delete_counter = nil

		blizzard_ball:set_facing(user:facing())
		blizzard_ball:set_hit_props(
			HitProps.from_card(props, user:context(), Drag.None)
		)

		blizzard_ball:set_texture(TEXTURE)

		local spell_anim = blizzard_ball:animation()
		spell_anim:load(TEXTURE_ANIM)
		spell_anim:set_state("0")
		spell_anim:set_playback(Playback.Loop)

		blizzard_ball.on_update_func = function(self)
			if delete_counter ~= nil then
				if delete_counter == 0 then self:delete() end
				delete_counter = delete_counter - 1
				return
			end

			local tile = self:current_tile()

			if not tile then
				self:delete()
				return
			end


			if not tile:is_walkable() then
				self:delete()
				return
			end

			local list = tile:find_obstacles(function(obs)
				if obs:owner() == nil then return false end
				return obs:hittable()
			end)

			if #list > 0 then
				if spell_anim:state() ~= "1" then
					spell_anim:set_state("1")
					spell_anim:set_playback(Playback.Loop)
				end

				for index = 1, #list, 1 do
					local slurp_victim = list[index]

					slurp_victim:erase()

					multiplier = multiplier + 1

					props.damage = base_damage * multiplier

					self:set_hit_props(HitProps.from_card(props, user:context(), Drag.None))

					Resources.play_audio(ABSORB_AUDIO, AudioBehavior.NoOverlap)
				end
			end

			self:attack_tile()

			if not self:is_sliding() then
				local dest = self:get_tile(self:facing(), 1)
				self:current_tile():set_state(TileState.Ice)

				if not dest then
					delete_counter = true
					return
				end

				if dest then
					self:slide(dest, 12, function()
						if not dest:is_walkable() then
							delete_counter = 6
						end
					end)
				end
			end
		end

		blizzard_ball.on_collision_func = function(self, other)
			local fx = bn_assets.HitParticle.new("AQUA")

			Field.spawn(fx, blizzard_ball:current_tile())
		end

		blizzard_ball.on_delete_func = function(self)
			self:erase()
		end

		blizzard_ball.can_move_to_func = function()
			-- Can't move to tiles that don't exist
			if not tile then return false end

			return true
		end

		Field.spawn(blizzard_ball, tile)
	end

	---@type Entity
	local navi
	---@type Animation
	local navi_animation

	action.on_execute_func = function(self, user)
		previously_visible = user:sprite():visible()
		local direction = user:facing()

		-- Setup the navi's sprite and animation.
		-- Done separately from the actual state and texture assignments for a reason.
		-- We need this to be accessible by other local functions down below.
		navi = Artifact.new(user:team())


		local navi_sprite = navi:sprite()
		navi_animation = navi:animation()

		navi:set_facing(direction)
		navi_sprite:set_texture(NAVI_TEXTURE)
		navi_animation:load(NAVI_ANIM_PATH)

		local spawn_tile = user:current_tile()

		ChipNaviLib.swap_in(navi, user, function()
			-- hole panel check
			if not navi:current_tile():is_walkable() then
				return
			end

			Resources.play_audio(APPEAR_AUDIO)

			navi_animation:set_state("CHARACTER_IDLE")

			navi_animation:on_complete(function()
				navi_animation:set_state("CHARACTER_KICK")

				navi_animation:on_frame(2, function()
					end_timer_started = true

					Resources.play_audio(LAUNCH_AUDIO)
					local sn_tile = user:get_tile(user:facing(), 1)
					attempt_blizzard_ball(sn_tile)
				end, true)
			end)
		end)

		Field.spawn(navi, spawn_tile)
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

	action.on_action_end_func = function()
		if previously_visible ~= nil then
			user:sprite():set_visible(previously_visible)
		end

		if navi and not navi:deleted() then
			navi:erase()
		end
	end

	return action
end
