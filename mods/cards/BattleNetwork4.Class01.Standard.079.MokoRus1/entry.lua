---@type BattleNetwork.Assets

local lance_texture =  "MokoRush.png"
local lance_anim_path = "MokoRush.animation"


---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_SWING_HAND")
	local function spawn_spell(props, tile, delay)
		local card_stop = false
		if card_stop == true then return end
		local spell = Spell.new(user:team())
		spell:set_facing(user:facing_away())
		spell:set_hit_props(
			HitProps.from_card(
				props,
				user:context(),
				Drag.new(tile:facing(), 1)
			)
		)


		spell:sprite():set_texture(lance_texture)
		local spell_anim = spell:animation()
		spell_anim:load(lance_anim_path)
		spell_anim:set_state("RUSH")
		spell_anim:set_playback(Playback.Loop)

		spell:set_offset(0, 0)

		Field.spawn(spell, tile)
		spell.on_update_func = function(self)
			delay = delay - 0.035
			local currenttile = self:current_tile()
			if delay <= 0 then
				if currenttile and not currenttile:is_edge() then
					self:attack_tile(currenttile)
				end

				if self:is_sliding() == false then
					local next_tile = currenttile:get_tile(self:facing(), 1)

					if next_tile == nil or next_tile:is_edge() or next_tile:is_walkable() == false then
						self:erase()
						return
					end

					self:slide(next_tile, 16)
				end
			end
		end
		spell.on_collision_func = function(self)
			self:erase()
		end
		return spell
	end
	local tiles = Field.find_tiles(function(tile)
						if not tile then return false end
                        if tile:team() == user:team() then return false end
                        if not tile:is_edge() then return false end
                        if tile:get_tile(user:facing_away(), 1):is_edge() then return false end
                        if tile:get_tile(user:facing_away(), 1) == nil then return false end
                        if tile:get_tile(user:facing_away(), 1):team() ~= user:team() then return true end
                        return false
	end)
	for i = 1, #tiles, 1 do
		if #tiles > 0 then
			local rng = math.random(#tiles)
			spawn_spell(props, tiles[rng], i)
			table.remove(tiles, rng)
		else
			return
		end
	end
	return action
end
