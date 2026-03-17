local bn_assets = require("BattleNetwork.Assets")

local spell_texture = bn_assets.load_texture("shockwave.png")
local spell_anim_path = bn_assets.fetch_animation_path("shockwave.animation")
local shockwave_sfx = bn_assets.load_audio("shockwave.ogg")

---@type SwordLib
local SwordLib = require("dev.konstinople.library.sword")

local Sword = SwordLib.new_sword()
Sword:set_frame_data({ { 1, 2 }, { 2, 2 }, { 3, 2 }, { 4, 15 } })
Sword:use_hand()

local function create_spell(user, hit_props)
	local spell = Spell.new(user:team())

	local facing = user:facing()

	spell:set_facing(facing)

	spell:set_tile_highlight(Highlight.Solid)

	spell:set_hit_props(hit_props)

	spell:set_texture(spell_texture)

	local spell_anim = spell:animation()
	spell_anim:load(spell_anim_path)

	spell_anim:set_state("FAST")

	spell.on_update_func = function(self)
		self:attack_tile()
	end

	spell.on_spawn_func = function()
		Resources.play_audio(shockwave_sfx)
	end

	spell_anim:on_frame(4, function()
		local dest = spell:get_tile(facing, 1)

		if dest ~= nil and dest:is_walkable() then
			Field.spawn(create_spell(user, hit_props), dest)
		end
	end)

	spell_anim:on_complete(function()
		spell:erase()
	end)

	return spell
end

function card_init(user, props)
	return Sword:create_action(user, function()
		local tiles = {
			user:get_tile(Direction.Up, 1),
			user:get_tile(user:facing(), 1),
			user:get_tile(Direction.Down, 1),
		}

		for i = 1, #tiles, 1 do
			local tile = tiles[i]

			if not tile then goto continue end
			if not tile:is_walkable() then goto continue end

			local hit_props = HitProps.from_card(props, user:context())
			local spell = create_spell(user, hit_props)

			Field.spawn(spell, tile)

			::continue::
		end
	end)
end
