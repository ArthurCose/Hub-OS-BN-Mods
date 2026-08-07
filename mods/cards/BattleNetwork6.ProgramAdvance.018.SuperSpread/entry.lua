local bn_assets = require("BattleNetwork.Assets")

local BUSTER_TEXTURE = bn_assets.load_texture("BN6_WideShot_Buster.png")
local BUSTER_ANIM_PATH = bn_assets.fetch_animation_path("BN6_WideShot_Buster.animation")

local SHOT_TEXTURE = bn_assets.load_texture("WideShot.png")
local SHOT_ANIM_PATH = bn_assets.fetch_animation_path("WideShot.animation")

local AUDIO = bn_assets.load_audio("panelshot2.ogg")

local function create_wideshot(user, props, is_last)
	local spell = Spell.new(user:team())

	local hit_props = HitProps.from_card(
		props,
		user:context()
	)

	if is_last == true then
		hit_props.flags = hit_props.flags | Hit.Flash
	end

	spell:set_facing(user:facing())
	spell:set_hit_props(hit_props)

	local attacking = false

	local anim = spell:animation()
	spell:set_texture(SHOT_TEXTURE)

	local buster_point = user:animation():get_point("BUSTER")
	local origin = user:sprite():origin()
	local fire_x = buster_point.x - origin.x + (21 - user:current_tile():width())
	local fire_y = buster_point.y - origin.y

	spell:set_offset(fire_x, fire_y)

	anim:load(SHOT_ANIM_PATH)
	anim:set_state("SPAWN")
	anim:set_playback(Playback.Once)
	anim:on_complete(function()
		-- Allowed to attack
		attacking = true

		anim:set_state("LOOP")
		anim:set_playback(Playback.Loop)
	end)

	local move_speed_table = { 6, 6, 7, 6 }
	local move_index = 1

	spell.on_update_func = function(spell)
		if not attacking then return end

		local tile = spell:current_tile()
		local tiles = {
			tile,
			tile:get_tile(Direction.Up, 1),
			tile:get_tile(Direction.Down, 1),
		}

		spell:attack_tiles(tiles)

		if spell:is_moving() then
			return
		end

		local dest = spell:get_tile(spell:facing(), 1)

		if not dest then
			spell:delete()
		end

		spell:slide(dest, move_speed_table[move_index])
		move_index = math.min(4, move_index + 1)
	end

	spell.on_collision_func = function()
		spell:delete()
	end

	spell.on_spawn_func = function()
		Resources.play_audio(AUDIO)
	end

	return spell
end

local frame_times = {
	{ 1, 2 }, { 1, 3 }, { 1, 2 }, { 1, 1 }, { 2, 3 }, { 3, 4 }, { 1, 6 },
	{ 2, 3 }, { 3, 4 }, { 1, 6 },
	{ 2, 3 }, { 4, 12 }
}

function card_init(user, props)
	local action = Action.new(user, "CHARACTER_SHOOT")
	action:override_animation_frames(frame_times)

	action.on_execute_func = function()
		user:set_counterable(true)

		local buster = action:create_attachment("BUSTER")
		buster:sprite():set_texture(BUSTER_TEXTURE)
		buster:sprite():set_layer(-1)

		local buster_anim = buster:animation()
		buster_anim:load(BUSTER_ANIM_PATH)

		buster_anim:set_state("SuprSpr", frame_times)

		buster_anim:on_frame(5, function()
			user:set_counterable(false)

			local tile = user:get_tile(user:facing(), 1)

			if tile then
				local shot = create_wideshot(user, props, false)
				Field.spawn(shot, tile)
			end
		end)

		buster_anim:on_frame(8, function()
			local tile = user:get_tile(user:facing(), 1)

			if tile then
				local shot = create_wideshot(user, props, false)
				Field.spawn(shot, tile)
			end
		end)

		buster_anim:on_frame(11, function()
			local tile = user:get_tile(user:facing(), 1)

			if tile then
				local shot = create_wideshot(user, props, true)
				Field.spawn(shot, tile)
			end
		end)
	end

	return action
end
