local bn_assets = require("BattleNetwork.Assets")

local SHOT_TEXTURE = bn_assets.load_texture("aurahead.greyscale.png")
local SHOT_ANIM_PATH = bn_assets.fetch_animation_path("aurahead.animation")

local AUDIO = bn_assets.load_audio("dust_chute2.ogg")
local palette1 = bn_assets.load_texture("aurahead.palette1.png")
local palette2 = bn_assets.load_texture("aurahead.palette2.png")
local palette3 = bn_assets.load_texture("aurahead.palette3.png")
local palette4 = bn_assets.load_texture("aurahead.palette4.png")
local palette5 = bn_assets.load_texture("aurahead.palette5.png")
local palette6 = bn_assets.load_texture("aurahead.palette6.png")

local function includes(list, value)
	for _, v in ipairs(list) do
		if v == value then
			return true
		end
	end

	return false
end

function card_init(user, props)
	user:set_counterable(true)
	local action = Action.new(user, "CHARACTER_SHOOT")

	local is_recipe = props.card_class == CardClass.Recipe

	local palettes = { palette1, palette2, palette3, palette4, palette5, palette6 }
	local palette_index = 1

	local frame_times = { { 1, 1 }, { 2, 2 }, { 3, 2 }, { 4, 25 } }

	local projectiles_spawned = 0

	if is_recipe then
		frame_times = {
			{ 1, 1 }, { 2, 2 }, { 3, 2 }, { 4, 10 },
			{ 1, 1 }, { 2, 2 }, { 3, 2 }, { 4, 10 },
			{ 1, 1 }, { 2, 2 }, { 3, 2 }, { 4, 10 },
			{ 1, 1 }, { 2, 2 }, { 3, 2 }, { 4, 10 },
			{ 1, 1 }, { 2, 2 }, { 3, 2 }, { 4, 10 },
			{ 4, 25 }
		}
	else
		if includes(props.tags, "AURAHEAD_PALETTE_2") then
			palette_index = 2
		elseif includes(props.tags, "AURAHEAD_PALETTE_3") then
			palette_index = 3
		elseif includes(props.tags, "AURAHEAD_PALETTE_4") then
			palette_index = 5
		elseif includes(props.tags, "AURAHEAD_PALETTE_5") then
			palette_index = 4
		elseif includes(props.tags, "AURAHEAD_PALETTE_6") then
			palette_index = 6
		end
	end

	action:override_animation_frames(frame_times)

	if is_recipe then
		action:create_step()
		action:set_lockout(ActionLockout.new_sequence())
	else
		action:set_lockout(ActionLockout.new_animation())
	end


	local function create_projectile()
		user:set_counterable(false)
		local spell = Spell.new(user:team())

		spell:set_facing(user:facing())

		local hit_props = HitProps.from_card(props, user:context(), Drag.None)
		if projectiles_spawned == 4 then hit_props.flags = hit_props.flags | Hit.Flash end

		spell:set_hit_props(hit_props)

		spell.on_spawn_func = function()
			projectiles_spawned = projectiles_spawned + 1
		end

		spell:set_texture(SHOT_TEXTURE)

		spell:set_palette(palettes[palette_index])

		local buster_point = user:animation():get_point("BUSTER")
		local origin = user:sprite():origin()
		local fire_x = buster_point.x - origin.x + (21 - user:current_tile():width())
		local fire_y = math.min(-25, buster_point.y - origin.y)

		spell:set_offset(fire_x, fire_y)

		local anim = spell:animation()

		anim:load(SHOT_ANIM_PATH)
		anim:set_state("AURA_HEAD_CHIP")

		local move_index = 1
		local flicker_rate = 3
		local flicker_timer = 0
		local move_speed_table = { 1, 4 }
		local target_tile = user:get_tile(user:facing(), 3)

		if is_recipe then
			for x = 1, Field.width(), 1 do
				local checktile = user:get_tile(user:facing(), x)
				if not checktile then break end
				if not checktile:is_edge() then goto continue end

				target_tile = user:get_tile(user:facing(), x)

				::continue::
			end
		end

		spell.on_update_func = function(self)
			if flicker_timer == 0 then self:attack_tile() end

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
				move_index = math.min(2, move_index + 1)
			end)
		end

		spell.on_collision_func = function(self, other)
			if flicker_timer > 0 then return end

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
			{ 2,  offset_sign * 4 },
			{ 2,  offset_sign * 5 },
			{ 2,  offset_sign * 6 },
			{ 24, offset_sign * 7 },
			{ 99, 0 }
		}

		if is_recipe then offsets[4][1] = 9 end

		local offset_elapsed = 0
		local offset_frame = 1

		local function reset_values()
			offset_frame = 1
			offset_elapsed = 0
		end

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
		buster_anim:set_state("BUSTER", frame_times)

		action.on_animation_end_func = function()
			user:set_counterable(false)
			action:end_action()
		end

		if is_recipe then
			for i = 2, 18, 4 do
				self:on_anim_frame(i, function()
					Resources.play_audio(AUDIO)

					Field.spawn(create_projectile(), user:current_tile())
				end)
			end

			for i = 5, 17, 4 do
				self:on_anim_frame(i, function()
					reset_values()

					palette_index = math.min(#palettes, palette_index + 1)
				end)
			end
		else
			self:on_anim_frame(2, function()
				Resources.play_audio(AUDIO)

				Field.spawn(create_projectile(), user:current_tile())
			end)
		end
	end
	return action
end
