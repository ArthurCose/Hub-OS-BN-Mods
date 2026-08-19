---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local AUDIO = bn_assets.load_audio("paneldamage.ogg")

local DRAIN_INTERVAL = 7 -- same as poison
local HIT_PROPS = HitProps.new(
	1,
	Hit.Drain | Hit.NoCounter | Hit.PierceInvis | Hit.RetainIntangible,
	Element.None
)

local function spawn_anubis_effect()
	local spell = Spell.new()
	spell:set_frozen(TurnGauge.frozen())

	local duration = 0
	local poof_artifact
	spell.on_update_func = function()
		if duration > 512 then
			spell:delete()
			return
		end

		-- drain
		if duration % DRAIN_INTERVAL == 1 then
			Field.find_characters(function(entity)
				if
						entity:hittable() and
						entity:ignoring_negative_tile_effects() and
						entity:current_tile():state() == TileState.Poison
				then
					entity:hit(HIT_PROPS)
				end

				return false
			end)
		end

		duration = duration + 1

		-- spawn poofs
		if poof_artifact and not poof_artifact:deleted() then
			return
		end

		local poison_tiles = Field.find_tiles(function(tile)
			return tile:state() == TileState.Poison
		end)

		if #poison_tiles == 0 then
			return
		end

		poof_artifact = bn_assets.ParticlePoof.new("BIG_PURPLE")
		Field.spawn(poof_artifact, poison_tiles[math.random(#poison_tiles)])
	end

	Field.spawn(spell, 0, 0)
end

function card_init(user)
	local action = Action.new(user, "CHARACTER_IDLE")
	action:set_lockout(ActionLockout.new_sequence())

	action.on_execute_func = function()
		local tile_list = Field.find_tiles(function(tile)
			return tile:can_set_state(TileState.Poison)
		end)

		local step = action:create_step()
		local cooldown = 0

		step.on_update_func = function()
			if #tile_list == 0 then
				step:complete_step()
				spawn_anubis_effect()
				return
			end

			if cooldown > 0 then
				cooldown = cooldown - 1
				return
			end

			Resources.play_audio(AUDIO)
			cooldown = 4

			local tile_i = math.random(#tile_list)
			local tile = tile_list[tile_i]

			-- swap remove
			tile_list[tile_i] = tile_list[#tile_list]
			tile_list[#tile_list] = nil

			Field.spawn(bn_assets.ParticlePoof.new(), tile)
			tile:set_state(TileState.Poison)
		end
	end

	return action
end
