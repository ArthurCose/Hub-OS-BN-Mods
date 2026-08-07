local bn_helpers = require("BattleNetwork.Assets")

local TANKCAN_TEXTURE = bn_helpers.load_texture("tank_cannon.png")
local TANKCAN_ANIM = bn_helpers.fetch_animation_path("tank_cannon.animation")
local BLAST_TEXTURE = bn_helpers.load_texture("tank_cannon_hit_effect.png")
local BLAST_ANIM = bn_helpers.fetch_animation_path("tank_cannon_hit_effect.animation")
local BACKROW_BLAST = bn_helpers.load_texture("tank_cannon_blast.png")
local BACKROW_BLAST_ANIM = bn_helpers.fetch_animation_path("tank_cannon_blast.animation")
local AUDIO = bn_helpers.load_audio("tankcannon_fire.ogg")
local IMPACT_AUDIO = bn_helpers.load_audio("tankcannon_blast.ogg")

local frame_data = ({ { 1, 37 } })

local function create_basic_effect(tile, hit_texture, hit_anim_path, hit_anim_state)
	local fx = Artifact.new()
	fx:set_texture(hit_texture)
	fx:set_layer(-3)

	local fx_anim = fx:animation()
	fx_anim:load(hit_anim_path)
	fx_anim:set_state(hit_anim_state)
	fx_anim:on_complete(function()
		fx:erase()
	end)

	Field.spawn(fx, tile)

	return fx
end

local function spawn_collision_explosion(tile)
	local sprite = Artifact.new()
	sprite:set_texture(BLAST_TEXTURE)

	local animation = sprite:animation()
	animation:load(BLAST_ANIM)
	animation:set_state("DEFAULT")
	animation:apply(sprite:sprite())
	animation:on_complete(function()
		sprite:delete()
	end)

	Field.spawn(sprite, tile)
end

local function create_back_attack(team, hit_props)
	local spell = Spell.new(team)
	spell:set_hit_props(hit_props)

	spell.on_update_func = function()
		spell:attack_tile()

		spawn_collision_explosion(spell:current_tile())

		spell:delete()
	end

	return spell
end

local function spawn_blast(team, facing, hit_props, tile)
	local blast = create_back_attack(team, hit_props)
	Field.spawn(blast, tile)

	local tile_up = tile:get_tile(Direction.Up, 1)
	local tile_down = tile:get_tile(Direction.Down, 1)

	if tile:state() == TileState.Cracked then
		tile:set_state(TileState.Broken)
	else
		tile:set_state(TileState.Cracked)
	end

	if (tile_up ~= nil and not tile_up:is_edge()) then
		blast = create_back_attack(team, hit_props)
		Field.spawn(blast, tile_up)

		if tile_up:state() == TileState.Cracked then
			tile_up:set_state(TileState.Broken)
		else
			tile_up:set_state(TileState.Cracked)
		end
	end

	if (tile_down ~= nil and not tile_down:is_edge()) then
		blast = create_back_attack(team, hit_props)
		Field.spawn(blast, tile_down)

		if tile_down:state() == TileState.Cracked then
			tile_down:set_state(TileState.Broken)
		else
			tile_down:set_state(TileState.Cracked)
		end
	end

	local effect = create_basic_effect(tile, BACKROW_BLAST, BACKROW_BLAST_ANIM, "DEFAULT")
	effect:set_facing(facing)
end

local function create_attack(user, props)
	local direction = user:facing()
	local spell = Spell.new(user:team())
	spell:set_hit_props(
		HitProps.from_card(
			props,
			user:context(),
			Drag.new(direction, Field.width())
		)
	)

	local back_hit_props = HitProps.from_card(
		props,
		user:context()
	)
	back_hit_props.flags = back_hit_props.flags & ~Hit.Drag

	local slide_started = false

	spell.on_update_func = function()
		local tile = spell:current_tile()
		tile:attack_entities(spell)

		if spell:is_moving() then
			return
		end

		if tile:is_edge() and slide_started then
			Field.shake(22, 30)

			Resources.play_audio(IMPACT_AUDIO, AudioBehavior.NoOverlap)

			local t = spell:get_tile(Direction.reverse(direction), 1)
			spawn_blast(spell:team(), direction, back_hit_props, t)

			spell:delete()
		end

		local dest = spell:get_tile(direction, 1)
		spell:slide(dest, 2)

		slide_started = true
	end

	spell.on_collision_func = function(_, other)
		spawn_collision_explosion(other:current_tile())

		Resources.play_audio(IMPACT_AUDIO, AudioBehavior.NoOverlap)

		spell:delete()
	end

	return spell
end

function card_init(user, props)
	local action = Action.new(user, "CHARACTER_SHOOT")
	action:override_animation_frames(frame_data)
	action:set_lockout(ActionLockout.new_animation())

	action.on_execute_func = function()
		user:set_counterable(true)
		local buster = action:create_attachment("BUSTER")
		local buster_sprite = buster:sprite()
		buster_sprite:set_texture(TANKCAN_TEXTURE)
		buster_sprite:set_layer(-1)
		buster_sprite:use_root_shader()

		local buster_anim = buster:animation()
		buster_anim:load(TANKCAN_ANIM)
		buster_anim:set_state("DEFAULT")

		buster_anim:on_frame(4, function()
			user:set_counterable(false)

			local tile = user:get_tile(user:facing(), 1)

			if tile then
				local blast = create_attack(user, props)
				Field.spawn(blast, tile)
			end

			Resources.play_audio(AUDIO, AudioBehavior.Default)
			Field.shake(10, 0.5 * 60)
		end)

		buster_anim:on_frame(5, function()
			local offset = -6
			if user:facing() == Direction.Left then
				offset = -offset
			end
			user:set_offset(offset, 0)
		end)

		buster_anim:on_frame(9, function()
			user:set_offset(0, 0)
		end)

		--using special counter timing for this so this chip is not complete garbage
		local countertimer = 0
		action.on_update_func = function()
			countertimer = countertimer + 1
			if countertimer >= 14 then
				user:set_counterable(false)
			end
		end
	end

	action.on_action_end_func = function()
		user:set_offset(0, 0)
		user:set_counterable(false)
	end

	return action
end
