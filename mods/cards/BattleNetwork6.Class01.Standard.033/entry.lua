local bn_assets = require("BattleNetwork.Assets")

local BUSTER_TEXTURE = bn_assets.load_texture("buster_satellite.png")
local BUSTER_ANIM_PATH = bn_assets.fetch_animation_path("buster_satellite.animation")

local SPELL_TEXTURE = bn_assets.load_texture("bn6_elec_pulse.png")
local SPELL_ANIM_PATH = bn_assets.fetch_animation_path("bn6_elec_pulse.animation")

local SFX = bn_assets.load_audio("elecpulse.ogg")

local function create_pulse(user, props)
	local spell = Spell.new(user:team())
	spell:set_facing(user:facing())

	local direction = user:facing()

	local drag = Drag.None

	if props.hit_flags & Hit.Drag == Hit.Drag then
		drag = Drag.new(Direction.reverse(direction), 1)
	end

	local hit_props = HitProps.from_card(
		props,
		user:context(),
		drag
	)

	if props.short_name == "DestPuls" then
		hit_props.flags = hit_props.flags | Hit.Blind | Hit.Paralyze
		hit_props.status_durations[Hit.Blind] = 1200
		hit_props.status_durations[Hit.Paralyze] = Hit.duration_for(Hit.Paralyze, 3)
	end

	spell:set_hit_props(hit_props)

	local spell_sprite = spell:sprite()
	spell_sprite:set_layer(-2)
	spell_sprite:set_texture(SPELL_TEXTURE)

	local buster_point = user:animation():get_point("BUSTER")
	local origin = user:sprite():origin()
	local offset = buster_point.y - origin.y + 10

	spell:set_offset(spell_sprite:offset().x, offset)

	local spell_anim = spell:animation()
	spell_anim:load(SPELL_ANIM_PATH)

	spell_anim:set_state(props.short_name)
	spell_anim:set_playback(Playback.Loop)

	-- building our tile list using `tiles[#tiles + 1]` to avoid storing nil in the list
	local tiles = {}

	tiles[#tiles + 1] = user:get_tile(direction, 1)

	local fork_tile = user:get_tile(direction, 2)

	if fork_tile then
		tiles[#tiles + 1] = fork_tile
		tiles[#tiles + 1] = fork_tile:get_tile(Direction.Up, 1)
		tiles[#tiles + 1] = fork_tile:get_tile(Direction.Down, 1)
	end

	local spell_time = 60 -- Lifetime of the hitboxes in frames
	local attacked = false

	spell.on_update_func = function()
		if spell_time <= 0 then
			spell:delete()
			return
		end

		spell_time = spell_time - 1

		if attacked == true then
			return
		end

		for _, tile in ipairs(tiles) do
			tile:set_highlight(Highlight.Solid)
		end

		spell:attack_tiles(tiles)
	end

	spell.on_collision_func = function()
		attacked = true
	end

	spell.on_attack_func = function(_, entity)
		if Player.from(entity) == nil then return end

		if props.short_name == "DestPuls" then
			entity:boost_augment("BattleNetwork6.Bugs.DamageHPBug", 2)
			entity:boost_augment("BattleNetwork6.Bugs.CustomHPBug", 1)
		end
	end

	Resources.play_audio(SFX)

	return spell
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local FRAMES = { { 1, 2 }, { 1, 1 }, { 1, 59 } }

	local action = Action.new(user, "CHARACTER_SHOOT")
	action:override_animation_frames(FRAMES)

	local start_cancel_timer = false

	action.on_execute_func = function()
		user:set_counterable(true)
		local buster = action:create_attachment("BUSTER")
		local buster_sprite = buster:sprite()
		buster_sprite:set_texture(BUSTER_TEXTURE)
		buster_sprite:set_layer(-1)
		buster_sprite:use_root_shader()
		local buster_anim = buster:animation()

		buster_anim:load(BUSTER_ANIM_PATH)
		buster_anim:set_state("WAIT")
		buster_anim:apply(buster_sprite)
		buster_anim:on_complete(function()
			buster_anim:set_state("LOOP")
			buster_anim:set_playback(Playback.Loop)
		end)

		action:on_anim_frame(2, function()
			user:set_counterable(false)

			start_cancel_timer = props.short_name == "ElcPuls2"

			local pulse = create_pulse(user, props)

			local tile = user:get_tile(user:facing(), 1)

			if tile then
				Field.spawn(pulse, tile)
			end
		end)
	end

	local cancel_timer = 0
	action.on_update_func = function()
		if start_cancel_timer == false then return end

		cancel_timer = cancel_timer + 1

		if cancel_timer < 15 then return end

		action:end_action()
	end

	action.on_action_end_func = function()
		user:set_counterable(false)
	end

	return action
end
