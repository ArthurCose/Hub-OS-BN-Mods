---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local AUDIO = bn_assets.load_audio("wind_burst.ogg")
local TEXTURE = Resources.load_texture("torn.png")

local tornado_spells = {}

local function spawn_attack(user, hit_props, spawn_tile)
	local spell = Spell.new(user:team())
	spell:set_facing(user:facing())
	spell:set_tile_highlight(Highlight.Solid)
	spell:set_texture(TEXTURE)
	spell:set_layer(-1)

	local anim = spell:animation()
	anim:load("torn.animation")
	anim:set_state("DEFAULT")
	anim:set_playback(Playback.Loop)

	hit_props.damage = math.max(10, hit_props.damage // 4)
	hit_props.flags = hit_props.flags & ~Hit.Flash
	spell:set_hit_props(hit_props)

	spell.on_spawn_func = function(self)
		self:current_tile():set_state(TileState.Normal)
	end

	local time = 0
	spell.on_update_func = function(self)
		if TurnGauge.frozen() == true then return end
		if time % 5 == 0 then
			self:attack_tile()
		end
		time = time + 1
		if time >= 20 then
			spell:delete()
		end
	end

	Field.spawn(spell, spawn_tile)

	tornado_spells[spawn_tile] = spell
end

local function has_tornado(tile)
	local spell = tornado_spells[tile]
	return spell and not spell:deleted()
end

---@param custom_state CustomTileState
function tile_state_init(custom_state)
	custom_state.on_entity_stop_func = function(self, entity, prev_tile)
		if entity:ignoring_negative_tile_effects() then return end

		entity:apply_status(Hit.Root, 20)

		local artifact = Artifact.new()
		artifact:set_texture("poof.png")
		artifact:set_never_flip(true)

		local artifact_animation = artifact:animation()
		artifact_animation:load("poof.animation")
		artifact_animation:set_state("DEFAULT")
		artifact_animation:on_complete(function()
			artifact:delete()
		end)

		Field.spawn(artifact, entity:current_tile())
	end

	custom_state.on_update_func = function(self, tile)
		if has_tornado(tile) then
			return
		end

		tile:find_spells(function(spell)
			if has_tornado(tile) then
				return false
			end

			local hit_props = spell:copy_hit_props()

			if hit_props.element == Element.Wind or hit_props.secondary_element == Element.Wind then
				spawn_attack(spell, hit_props, tile)
				Resources.play_audio(AUDIO, AudioBehavior.NoOverlap)
				tile:set_state(TileState.Normal)
			end

			return false
		end)
	end
end
