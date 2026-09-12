local bn_assets = require("BattleNetwork.Assets")

local spell_texture = bn_assets.load_texture("shockwave.png")
local spell_anim_path = bn_assets.fetch_animation_path("shockwave.animation")
local shockwave_sfx = bn_assets.load_audio("shockwave.ogg")

---@type SwordLib
local SwordLib = require("dev.konstinople.library.sword")

local Sword = SwordLib.new_sword()
Sword:set_frame_data({ { 1, 2 }, { 2, 2 }, { 3, 2 }, { 4, 15 } })
Sword:use_hand()

---@param team Team
---@param facing Direction
---@param hit_props HitProps
---@param spawn_tile Tile?
local function spawn_spell(team, facing, hit_props, spawn_tile)
	if not spawn_tile or not spawn_tile:is_walkable() then
		return
	end

	local spell = Spell.new(team)
	spell:set_texture(spell_texture)
	spell:set_facing(facing)
	spell:set_hit_props(hit_props)
	spell:set_tile_highlight(Highlight.Solid)

	local spell_anim = spell:animation()
	spell_anim:load(spell_anim_path)
	spell_anim:set_state("MEDIUM")

	spell.on_update_func = function(self)
		self:attack_tile()
	end

	spell.on_spawn_func = function()
		Resources.play_audio(shockwave_sfx)
	end

	spell_anim:on_frame(4, function()
		local dest = spell:get_tile(facing, 1)

		local targets = Field.find_nearest_characters(spell, function(character)
			return not character:current_tile():is_edge() and character:team() ~= team
		end)

		local spell_tile = spell:current_tile()

		local function validate_by_facing(tile)
			if (facing == Direction.Left and tile:x() >= spell_tile:x()) or (facing == Direction.Right and tile:x() <= spell_tile:x()) then return nil end

			if spell_tile:y() > tile:y() then
				return Direction.join(Direction.Up, facing)
			elseif spell_tile:y() < tile:y() then
				return Direction.join(Direction.Down, facing)
			else
				return facing
			end
		end

		for i = 1, #targets, 1 do
			local tile = targets[i]:current_tile()
			local valid_facing = validate_by_facing(tile)

			if valid_facing then
				dest = spell:get_tile(valid_facing, 1)
				break
			end
		end

		spawn_spell(team, facing, hit_props, dest)
	end)

	spell_anim:on_complete(function()
		spell:erase()
	end)

	Field.spawn(spell, spawn_tile)
end

function card_init(user, props)
	return Sword:create_action(user, function()
		local tile = user:get_tile(user:facing(), 1)

		local hit_props = HitProps.from_card(props, user:context())
		local team = user:team()
		local facing = user:facing()
		spawn_spell(team, facing, hit_props, tile)
	end)
end
