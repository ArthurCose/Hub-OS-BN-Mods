local bn_helpers = require("BattleNetwork.Assets")

local BUSTER_TEXTURE = bn_helpers.load_texture("spread_buster.png")
local BUSTER_ANIM_PATH = bn_helpers.fetch_animation_path("spread_buster.animation")
local BURST_TEXTURE = bn_helpers.load_texture("spread_impact.png")
local BURST_ANIM_PATH = bn_helpers.fetch_animation_path("spread_impact.animation")
local AUDIO = bn_helpers.load_audio("spreader.ogg")

local function spawn_spread_burst(tile, user, props)
	local team = user:team()
	local fx = Artifact.new()
	fx:set_texture(BURST_TEXTURE)
	fx:animation():load(BURST_ANIM_PATH)
	fx:animation():set_state("DEFAULT")
	fx:animation():on_complete(function()
		fx:erase()
	end)

	fx:set_elevation(8.0)

	local burst_spell = Spell.new(team)

	burst_spell:set_hit_props(
		HitProps.from_card(
			props,
			user:context(),
			Drag.None
		)
	)

	burst_spell.on_collision_func = function(self)
		self:erase()
	end

	if tile and not tile:is_edge() then
		Field.spawn(fx, tile)
		tile:attack_entities(burst_spell)
	end
end

local function create_attack(user, props)
	local team = user:team()
	local spell = Spell.new(team)
	local direction = user:facing()

	spell:set_facing(direction)

	spell:set_hit_props(
		HitProps.from_card(
			props,
			user:context(),
			Drag.None
		)
	)

	local hit_tiles = {}
	local hit_tiles_index = 1
	local hits_tracked = 0
	local hit_timer = 0
	local has_collided = false

	spell.on_update_func = function()
		spell:attack_tile()

		if has_collided then
			hit_timer = hit_timer + 1

			-- Strike every ten frames.
			if hit_timer % 10 == 0 then
				-- Strike tiles
				for i = 1, #hit_tiles[hit_tiles_index], 1 do
					local spawn_tile = hit_tiles[hit_tiles_index][i]
					spawn_spread_burst(spawn_tile, user, props)
				end

				-- Update tracking of hits to delete accurately
				hits_tracked = hits_tracked + 1

				hit_tiles_index = hit_tiles_index + 1
				if hit_tiles_index > 2 then hit_tiles_index = 1 end

				-- If we reach or exceed five attacks, delete.
				-- Since the center tile is struck each rotation, 5 attacks will hit the center 10 times.
				if hits_tracked >= 10 then
					has_collided = false
					spell:delete()
				end
			end

			return
		end

		if spell:is_moving() then
			return
		end

		local dest = spell:get_tile(direction, 1)

		if not dest then
			spell:delete()
		end

		spell:slide(dest, 2)
	end

	spell.on_collision_func = function()
		if not has_collided then
			has_collided = true
			hits_tracked = hits_tracked + 1

			local tile = spell:current_tile()
			table.insert(hit_tiles, {
				tile,
				tile:get_tile(Direction.UpLeft, 1),
				tile:get_tile(Direction.UpRight, 1),
				tile:get_tile(Direction.DownLeft, 1),
				tile:get_tile(Direction.DownRight, 1)
			})
			table.insert(hit_tiles, {
				tile,
				tile:get_tile(Direction.Left, 1),
				tile:get_tile(Direction.Right, 1),
				tile:get_tile(Direction.Up, 1),
				tile:get_tile(Direction.Down, 1)
			})
		end
	end

	Resources.play_audio(AUDIO)

	return spell
end

function card_init(user, props)
	local action = Action.new(user, "CHARACTER_SHOOT")
	action:override_animation_frames({ { 1, 1 }, { 2, 3 }, { 3, 3 }, { 1, 15 } })

	action.on_execute_func = function()
		user:set_counterable(true)

		local buster = action:create_attachment("BUSTER")
		local buster_sprite = buster:sprite()
		buster_sprite:set_texture(BUSTER_TEXTURE)
		buster_sprite:set_layer(-1)
		buster_sprite:use_root_shader()

		local buster_anim = buster:animation()
		buster_anim:load(BUSTER_ANIM_PATH)
		buster_anim:set_state("DEFAULT")
	end

	action:on_anim_frame(3, function()
		user:set_counterable(false)

		local tile = user:get_tile(user:facing(), 1)

		if tile then
			local attack = create_attack(user, props)
			Field.spawn(attack, tile)
		end
	end)

	action.on_action_end_func = function()
		user:set_counterable(false)
	end

	return action
end
