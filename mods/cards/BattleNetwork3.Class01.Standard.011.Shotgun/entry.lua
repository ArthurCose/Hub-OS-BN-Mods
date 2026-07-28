local bn_assets = require("BattleNetwork.Assets")

local BUSTER_TEXTURE = bn_assets.load_texture("spread_buster.png")
local BUSTER_ANIM_PATH = bn_assets.fetch_animation_path("spread_buster.animation")
local BURST_TEXTURE = bn_assets.load_texture("spread_impact.png")
local BURST_ANIM_PATH = bn_assets.fetch_animation_path("spread_impact.animation")
local SFX = bn_assets.load_audio("spreader.ogg")

---@param user Entity
---@param hit_props HitProps
local function create_attack(user, hit_props)
	local direction = user:facing()

	local spell = Spell.new(user:team())
	spell:set_facing(direction)
	spell:set_hit_props(hit_props)

	spell.on_update_func = function()
		spell:attack_tile()

		if spell:is_moving() then
			return
		end

		local dest = spell:get_tile(direction, 1)

		if dest then
			spell:slide(dest, 2)
		else
			spell:delete()
		end
	end

	spell.on_collision_func = function()
		if spell:deleted() then
			return
		end

		local tile = spell:current_tile()

		local burst_tiles = {
			tile,
			tile:get_tile(direction, 1),
		}

		for i = 1, #burst_tiles, 1 do
			local spawn_tile = burst_tiles[i]

			if not spawn_tile or spawn_tile:is_edge() then
				goto continue
			end

			local burst = Artifact.new()
			burst:set_texture(BURST_TEXTURE)

			local burst_anim = burst:animation()
			burst_anim:load(BURST_ANIM_PATH)
			burst_anim:set_state("DEFAULT")
			burst_anim:on_complete(function()
				burst:erase()
			end)

			burst:set_elevation(8.0)

			Field.spawn(burst, spawn_tile)

			-- hit side tiles, avoid hitting the center tile twice
			if spawn_tile ~= tile then
				spell:attack_tile(spawn_tile)
			end

			::continue::
		end

		spell:delete()
	end

	return spell
end

function card_init(user, props)
	local action = Action.new(user, "CHARACTER_SHOOT")
	action:override_animation_frames({
		{ 1, 1 },
		{ 2, 2 },
		{ 3, 1 },
		{ 4, 16 }
	})

	action.on_execute_func = function()
		-- buster
		local buster = action:create_attachment("BUSTER")
		local buster_sprite = buster:sprite()
		buster_sprite:set_texture(user:texture())
		buster_sprite:set_layer(-2)
		buster_sprite:use_root_shader(true)
		buster_sprite:set_palette(user:palette())

		local buster_anim = buster:animation()
		buster_anim:copy_from(user:animation())
		buster_anim:set_state("BUSTER")

		-- flare
		local flare_attachment = buster:create_attachment("ENDPOINT")
		local flare_sprite = flare_attachment:sprite()
		flare_sprite:set_texture(BUSTER_TEXTURE)

		local flare_anim = flare_attachment:animation()
		flare_anim:load(BUSTER_ANIM_PATH)
		flare_anim:set_state("FLARE")

		-- spawn attack
		action:on_anim_frame(2, function()
			local tile = user:get_tile(user:facing(), 1)

			if tile then
				Resources.play_audio(SFX)

				local spell = create_attack(user, props)
				Field.spawn(spell, tile)
			end
		end)
	end

	return action
end
