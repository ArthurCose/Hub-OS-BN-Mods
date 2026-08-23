local bn_assets = require("BattleNetwork.Assets")
local AUDIO = bn_assets.load_audio("paneldamage.ogg")

function card_init(user, props)
	local action = Action.new(user, "CHARACTER_IDLE")
	action:set_lockout(ActionLockout.new_sequence())

	action.on_execute_func = function()
		local tiles = Field.find_tiles(function(tile)
			return not tile:is_reserved() and tile:can_set_state(TileState.Broken)
		end)

		local step = action:create_step()
		local cooldown = 0

		step.on_update_func = function()
			if #tiles == 0 then
				step:complete_step()
				return
			end

			if cooldown > 0 then
				cooldown = cooldown - 1
				return
			end

			Resources.play_audio(AUDIO)

			local tile_i = math.random(#tiles)
			local tile = tiles[tile_i]

			--swap remove
			tiles[tile_i] = tiles[#tiles]
			tiles[#tiles] = nil

			Field.spawn(bn_assets.ParticlePoof.new(), tile)
			tile:set_state(TileState.Broken)

			cooldown = 4
		end
	end

	return action
end
