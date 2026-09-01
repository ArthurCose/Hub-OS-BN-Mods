local bn_assets = require("BattleNetwork.Assets")
local battle_helpers = require("Battle.Helpers")

local SPELL_TEXTURE = Resources.load_texture("element_planets.png")
local SPELL_ANIM_PATH = _folder_path .. ("element_planets.animation")

local IMPACT_TEXTURE = bn_assets.load_texture("bn6_hit_effects.png")
local IMPACT_ANIM_PATH = bn_assets.fetch_animation_path("bn6_hit_effects.animation")

local THUNDER_AUDIO = bn_assets.load_audio("colorpt_buzz.ogg")

-- forward decl
local create_spell

function card_init(user, props)
	local card_action = Action.new(user, "CHARACTER_SHOOT")

	-- override animation

	local frame_data = { { 1, 1 }, { 2, 2 }, { 3, 2 }, { 1, 30 } }

	card_action:override_animation_frames(frame_data)

	card_action.on_execute_func = function()
		user:set_counterable(true)
		-- setup buster attachment
		local buster_attachment = card_action:create_attachment("BUSTER")

		local buster_sprite = buster_attachment:sprite()
		buster_sprite:set_texture(user:texture())
		buster_sprite:set_layer(-2)
		buster_sprite:use_root_shader()
		buster_sprite:set_palette(user:palette())

		local buster_animation = buster_attachment:animation()
		buster_animation:copy_from(user:animation())
		buster_animation:set_state("BUSTER", frame_data)

		card_action:on_anim_frame(2, function()
			user:set_counterable(false)

			local shot = create_spell(user, props)
			shot:set_offset(0, -10)

			local tile = user:get_tile(user:facing(), 1)

			Field.spawn(shot, tile)
		end)
	end

	return card_action
end

local function get_chase_direction(entity, aggressor_id)
	local result = Direction.None
	local direction_table = { Direction.Up, Direction.Down, Direction.Left, Direction.Right }

	local enemy_list = Field.find_nearest_characters(entity, function(character)
		if not character or character:id() == aggressor_id then return false end
		if character:deleted() or character:will_erase_eof() then return false end
		if not character:spawned() then return false end
		return not character:is_team(entity:team()) and character:hittable()
	end)

	local own_tile = entity:current_tile()

	if #enemy_list > 0 then
		local target = enemy_list[1]
		local target_tile = target:current_tile()
		local own_coordinates = { x = own_tile:x(), y = own_tile:y() }
		local target_coordinates = { x = target_tile:x(), y = target_tile:y() }

		if own_coordinates == target_coordinates then
			result = direction_table[math.random(1, #direction_table)]
		elseif own_coordinates.x < target_coordinates.x then
			result = Direction.Right
		elseif own_coordinates.x > target_coordinates.x then
			result = Direction.Left
		elseif own_coordinates.y < target_coordinates.y then
			result = Direction.Down
		elseif own_coordinates.y > target_coordinates.y then
			result = Direction.Up
		end
	else
		result = direction_table[math.random(1, #direction_table)]
	end

	if own_tile:get_tile(result, 1):is_edge() then
		result = Direction.reverse(result)
	end

	return result
end

function create_spell(user, props)
	local spell = Spell.new(user:team())
	local random_type = math.random(1, 4)

	local timer = 300
	local slide_timer = 60
	local paralyze_timer = 90
	local state_prefix = "WOOD_"
	local AUDIO = THUNDER_AUDIO

	if random_type == 1 then
		timer = 300
		slide_timer = 40
		state_prefix = "WOOD_"
		props.damage = 40
		props.element = Element.Wood
		AUDIO = THUNDER_AUDIO
	elseif random_type == 2 then
		timer = 300
		slide_timer = 40
		state_prefix = "ELEC_"
		props.damage = 40
		props.element = Element.Elec
		AUDIO = THUNDER_AUDIO
	elseif random_type == 3 then
		timer = 300
		slide_timer = 40
		state_prefix = "AQUA_"
		props.damage = 40
		props.element = Element.Aqua
		AUDIO = THUNDER_AUDIO
	elseif random_type == 4 then
		timer = 300
		slide_timer = 40
		state_prefix = "FIRE_"
		props.damage = 40
		props.element = Element.Fire
		AUDIO = THUNDER_AUDIO
	end

	spell:set_facing(user:facing())
	spell:set_hit_props(
		HitProps.from_card(
			props,
			user:context(),
			Drag.None
		)
	)

	spell:set_tile_highlight(Highlight.Solid)

	local anim = spell:animation()
	spell:set_texture(SPELL_TEXTURE)


	anim:load(SPELL_ANIM_PATH)
	anim:set_state(state_prefix .. "PLANET")
	anim:set_playback(Playback.Loop)

	local aggressor_id = user:id()
	spell.on_update_func = function(self)
		if timer > 0 then
			timer = timer - 1
		else
			spell.on_update_func = nil
			anim:set_state(state_prefix .. "PLANET_END")
			anim:on_complete(function()
				self:delete()
			end)
			return
		end

		local tile = self:current_tile()

		self:attack_tile()

		if self:is_sliding() == false then
			if tile:is_edge() then self:delete() end

			local dest = tile:get_tile(get_chase_direction(self, aggressor_id), 1)

			self:slide(dest, slide_timer)
		end
	end

	spell.on_collision_func = function(self, other)
		local tile = self:current_tile()

		if random_type == 1 then
			battle_helpers.spawn_visual_artifact(tile, IMPACT_TEXTURE, IMPACT_ANIM_PATH, "WOOD", 0, -other:height() / 2)
		elseif random_type == 2 then
			battle_helpers.spawn_visual_artifact(tile, IMPACT_TEXTURE, IMPACT_ANIM_PATH, "ELEC", 0, -other:height() / 2)
		elseif random_type == 3 then
			battle_helpers.spawn_visual_artifact(tile, IMPACT_TEXTURE, IMPACT_ANIM_PATH, "AQUA", 0, -other:height() / 2)
		elseif random_type == 4 then
			battle_helpers.spawn_visual_artifact(tile, IMPACT_TEXTURE, IMPACT_ANIM_PATH, "FIRE", 0, -other:height() / 2)
		end

		self:delete()
	end

	spell.on_delete_func = function(self)
		self:erase()
	end

	spell.can_move_to_func = function(tile)
		return true
	end

	spell.on_spawn_func = function()
		Resources.play_audio(AUDIO)
	end

	return spell
end
