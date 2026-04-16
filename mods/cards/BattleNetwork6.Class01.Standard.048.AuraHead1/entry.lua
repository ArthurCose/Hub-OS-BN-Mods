local bn_assets = require("BattleNetwork.Assets")

local SHOT_TEXTURE = bn_assets.load_texture("AuraHead.png")
local SHOT_ANIM_PATH = bn_assets.fetch_animation_path("AuraHead.animation")

local AUDIO = bn_assets.load_audio("dust_chute2.ogg")

function card_init(user, props)
	local action = Action.new(user, "CHARACTER_SHOOT")

	local frame_times = { { 1, 2 }, { 1, 32 } }

	action:override_animation_frames(frame_times)
	action:set_lockout(ActionLockout.new_animation())

	local function create_projectile()
		local spell = Spell.new(user:team())
		spell:set_facing(user:facing())
		spell:set_hit_props(
			HitProps.from_card(
				props,
				user:context(),
				Drag.None
			)
		)

		local anim = spell:animation()
		spell:set_texture(SHOT_TEXTURE)

		local buster_point = user:animation():get_point("BUSTER")
		local origin = user:sprite():origin()
		local fire_x = buster_point.x - origin.x + (21 - user:current_tile():width())
		local fire_y = buster_point.y - origin.y

		spell:set_offset(fire_x, fire_y)

		anim:load(SHOT_ANIM_PATH)
		anim:set_state("AURA_HEAD_CHIP")

		local move_index = 1
		local flicker_rate = 3
		local flicker_timer = 0
		local move_speed_table = { 1, 3, 2 }
		local target_tile = user:get_tile(user:facing(), 3)

		spell.on_update_func = function(self)
			self:attack_tile()

			if self:is_moving() then return end

			if self:get_tile(self:facing(), 1) == nil then
				self:erase()
				return
			end

			if self:current_tile() == target_tile then
				flicker_timer = flicker_timer + 1

				if flicker_timer == 30 then
					self:erase()
					return
				end

				if flicker_timer % flicker_rate == 0 then self:sprite():set_visible(not self:sprite():visible()) end

				return
			end

			local dest = self:get_tile(spell:facing(), 1)

			self:slide(dest, move_speed_table[move_index], function()
				move_index = math.min(3, move_index + 1)
			end)
		end

		spell.on_collision_func = function(self, other)
			local hit = bn_assets.HitParticle.new("BREAK", math.random(-4, 4), math.random(-8, 10))

			Field.spawn(hit, other:current_tile())

			target_tile = other:get_tile(other:facing_away(), 1)
		end

		return spell
	end

	local original_offset;

	action.on_execute_func = function(self, user)
		-- obtain direction user is facing to not call this more than once
		local facing = user:facing()

		-- handle offset animation
		original_offset = user:offset()

		local offset_sign = -1
		if facing == Direction.Left then offset_sign = 1 end
		-- [duration, offset_x][]
		local offsets = {
			{ 0,  offset_sign * 4 },
			{ 0,  offset_sign * 5 },
			{ 0,  offset_sign * 6 },
			{ 31, offset_sign * 7 },
			{ 99, 0 }
		}

		local offset_elapsed = 0
		local offset_frame = 1

		if user:has_defense(DefensePriority.Barrier) then props.damage = props.damage + 50 end

		action.on_update_func = function()
			local current_frame = offsets[offset_frame]

			if offset_elapsed >= current_frame[1] then
				offset_frame = offset_frame + 1
				current_frame = offsets[offset_frame]
				offset_elapsed = 0
			end

			offset_elapsed = offset_elapsed + 1

			user:set_offset(original_offset.x + current_frame[2], original_offset.y)
		end

		action.on_action_end_func = function()
			if not original_offset then return end
			user:set_offset(original_offset.x, original_offset.y)
		end

		-- buster
		local buster = self:create_attachment("BUSTER")
		local buster_sprite = buster:sprite()
		buster_sprite:set_texture(user:texture())
		buster_sprite:set_layer(-2)
		buster_sprite:use_root_shader(true)
		buster_sprite:set_palette(user:palette())

		local buster_anim = buster:animation()
		buster_anim:copy_from(user:animation())
		buster_anim:set_state("BUSTER", { { 1, 2 }, { 1, 32 } })

		buster_anim:on_frame(2, function()
			Resources.play_audio(AUDIO)

			Field.spawn(create_projectile(), user:current_tile())
		end)
	end
	return action
end
