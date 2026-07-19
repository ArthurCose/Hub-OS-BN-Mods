---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.sword
local SwordLib = require("dev.konstinople.library.sword")

local sword = SwordLib.new_sword()
sword:use_hand()

local TEXTURE = "MokoRush.png"
local ANIM_PATH = "MokoRush.animation"
local SFX = bn_assets.load_audio("dragon2.ogg") -- might not be the right sound

local DELAY = 33
local SLIDE_TIME = 14

local function spawn_moloko(team, facing, hit_props, delay, tile)
	local spell = Spell.new(team)
	spell:set_facing(facing)
	spell:set_texture(TEXTURE)
	spell:set_hit_props(hit_props)

	local spell_anim = spell:animation()
	spell_anim:load(ANIM_PATH)
	spell_anim:set_state("RUSH")
	spell_anim:set_playback(Playback.Loop)

	local time = 0

	spell.on_update_func = function(spell)
		time = time + 1

		if time % 11 == 0 then
			local particle = bn_assets.ParticlePoof.new("SMALL")
			particle:set_offset(spell:movement_offset().x, 0)
			particle:set_layer(-5)
			Field.spawn(particle, spell:current_tile())
		end

		delay = delay - 1

		if delay > 0 then
			return
		end

		local current_tile = spell:current_tile()

		if current_tile and not current_tile:is_edge() then
			spell:attack_tile(current_tile)
		end

		if spell:is_moving() then
			return
		end

		local next_tile = current_tile:get_tile(spell:facing(), 1)

		if not next_tile or next_tile:is_edge() or not next_tile:is_walkable() then
			spell:erase()
			return
		end

		spell:slide(next_tile, SLIDE_TIME)
	end

	spell.on_collision_func = function()
		spell:erase()
	end

	Field.spawn(spell, tile)
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	return sword:create_action(user, function()
		local moloko_facing = user:facing_away()
		local hit_props = HitProps.from_card(
			props,
			user:context(),
			Drag.new(moloko_facing, 1)
		)

		local tiles = Field.find_tiles(function(tile)
			if not tile:is_edge() or tile:facing() ~= moloko_facing then
				return false
			end

			local tile_ahead = tile:get_tile(moloko_facing, 1)
			if not tile_ahead or not tile_ahead:is_walkable() then
				return false
			end

			return true
		end)

		if #tiles > 0 then
			Resources.play_audio(SFX)
		end

		for i = 1, #tiles do
			local tile = table.remove(tiles, math.random(#tiles))
			spawn_moloko(user:team(), moloko_facing, hit_props, (i - 1) * DELAY, tile)
		end
	end)
end
