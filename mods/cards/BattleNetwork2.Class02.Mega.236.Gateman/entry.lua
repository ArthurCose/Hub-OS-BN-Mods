---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
-- Assets
local GATEMAN_TEXTURE = Resources.load_texture("Gateman.png")
local GATEMAN_ANIM_PATH = "Gateman.animation"
local AUDIO = Resources.load_audio("drop.ogg")
local user_direction
local bird_attacks



---@param user Entity
---@param props CardProperties
function card_init(user, props)
	-- Props overrides (optional)
	local end_timer = 12 + 6 * (Field.width() + 2)
	local end_timer_started = false
	local previously_visible = user:sprite():visible()

	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())
	action:create_step()
	---@type Entity
	local Gateman
	---@type Animation
	local Gateman_animation


	action.on_execute_func = function(self, user)
		bird_attacks = 0
		previously_visible = user:sprite():visible()
		user_direction = user:facing()
		local start_x = 0

		-- Setup the Gateman's sprite and animation.
		-- Done separately from the actual state and texture assignments for a reason.
		-- We need this to be accessible by other local functions down below.
		Gateman = Artifact.new(user:team())

		local Gateman_sprite = Gateman:sprite()
		local tags = {}
		for tag in ipairs(props.tags) do
			table.insert(tags, tag)
		end
		local birds = 3
		for i = 1, #props.tags do
			if props.tags[i] == "V2" then
				birds = 4
				break
			else
				if props.tags[i] == "V3" then
					birds = 5
					break
				end
			end
		end

		local bird_spawns = 0
		Gateman_animation = Gateman:animation()

		Gateman:set_facing(user_direction)
		Gateman_sprite:set_texture(GATEMAN_TEXTURE)
		Gateman_animation:load(GATEMAN_ANIM_PATH)

		local user_tile = user:current_tile()
		local spawn_tile = user_tile:get_tile(user_direction, 1)

		ChipNaviLib.swap_in(Gateman, user, function()
			Gateman_animation:set_state("GATE_OPEN")
			Gateman_animation:on_complete(function()
				Gateman_animation:set_state("BIRB_SPAWN")
				Gateman_animation:set_playback(Playback.Loop)
				Gateman_animation:on_frame(3, function()
					Resources.play_audio(AUDIO)
				end)
				Gateman_animation:on_frame(8, function()
					bird_spawns = bird_spawns + 1
					bird_march(user, props, user_tile)

					if bird_spawns == birds then
						Gateman_animation:set_state("GATE_OPEN")
						Gateman_animation:set_playback(Playback.Reverse)
						Gateman_animation:on_complete(function()
							Gateman_animation:set_state("IDLE")
							Gateman_animation:set_playback(Playback.Loop)
							Gateman_animation:on_complete(function()
								if bird_attacks == birds then
									ChipNaviLib.swap_in(user, Gateman, function()
										action:end_action()
									end)
								end
							end)
						end)
					end
				end)
			end)
		end)

		Field.spawn(Gateman, user_tile)
	end

	action.on_update_func = function()
		if not end_timer_started then
			return
		end
		end_timer = end_timer - 1
	end

	action.on_action_end_func = function()
		if previously_visible then
			user:reveal()
		else
			user:hide()
		end
	end

	return action
end

function bird_march(user, props, spawn_tile)
	local shot = Spell.new(user:team())
	shot:set_facing(user:facing())
	shot:set_texture(GATEMAN_TEXTURE)
	local shot_anim = shot:animation()
	shot_anim:load(GATEMAN_ANIM_PATH)
	shot_anim:set_state("BIRB_MARCH")
	shot_anim:set_playback(Playback.Loop)
	local hit_props = HitProps.from_card(props, user:context(), Drag.None)
	shot:set_hit_props(hit_props)

	shot.on_update_func = function(self)
		local tile = self:current_tile()

		if not tile:is_walkable() then
			local artifact = bn_assets.MobMove.new("MEDIUM_START")
			local offset = shot:movement_offset()
			artifact:set_offset(offset.x, offset.y)
			Field.spawn(artifact, self:current_tile())
			self:delete()
			return
		end
		self:attack_tile(tile)

		if self:is_sliding() == false then
			if tile:is_edge() then self:delete() end
			local dest = self:get_tile(self:facing(), 1)

			self:slide(dest, 8)
		end
	end

	shot.on_collision_func = function(self, other)
		shot:delete()
	end
	
	shot.on_delete_func = function(self)
		bird_attacks = bird_attacks + 1
		self:erase()
	end

	Field.spawn(shot, spawn_tile)
end
