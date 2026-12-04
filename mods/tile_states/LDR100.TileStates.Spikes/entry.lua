local bn_assets = require("BattleNetwork.Assets")

local AUDIO = bn_assets.load_audio("panelthrow.ogg")
local TEXTURE = bn_assets.load_texture("bn6_kunai.png")
local SPELL_ANIM_PATH = bn_assets.fetch_animation_path("bn6_kunai.animation")

local function try_hit(entity)
	if not entity:hittable() then return end
	if entity:intangible() then return end
	if entity:ignoring_negative_tile_effects() then return end
	if entity:element() == Element.Break then return end

	local props = HitProps.new(10, Hit.None, Element.None)

	local tile = entity:current_tile()

	local spell = Spell.new(Team.Other)

	spell:set_hit_props(props)

	spell.on_update_func = function(self)
		if TurnGauge.frozen() == true then return end
		self:attack_tile()
	end

	spell.on_attack_func = function(self, other)
		if other:is_dragged() then
			local dmg = math.floor(other:max_health() * 0.03)
			other:set_health(math.max(1, other:health() - dmg))
			other:apply_status(Hit.BleedGohan, 300)
			local hit_fx = bn_assets.HitParticle.new("BLOOD", math.random(-10, 10),
				math.random(-10, 10) - entity:height() / 2)
			Field.spawn(hit_fx, tile)
		end
	end

	spell.on_collision_func = function(self, other)
		local hit_fx = bn_assets.HitParticle.new("PEASHOT", math.random(-10, 10),
			math.random(-10, 10) - entity:height() / 2)
		Field.spawn(hit_fx, tile)
	end

	Field.spawn(spell, tile)
end

local function create_attack(attk, spawn_tile)
	if not spawn_tile then return end
	local spell = Spell.new(Team.Other)

	local hits = 4
	spell:set_facing(attk:facing())
	spell:set_tile_highlight(Highlight.Solid)
	spell:set_texture(TEXTURE)
	spell:sprite():set_layer(-1)

	local props = HitProps.new(5, Hit.Flinch, Element.None)

	local do_once = true
	spell.on_update_func = function(self)
		if do_once then
			local anim = spell:animation()
			anim:load(SPELL_ANIM_PATH)
			anim:set_state("SPIN")

			spell:set_hit_props(props)
			anim:apply(spell:sprite())

			anim:set_playback(Playback.Loop)

			anim:on_complete(function()
				if hits > 1 then
					hits = hits - 1
					local hitbox = Hitbox.new(spell:team())
					hitbox:set_hit_props(spell:copy_hit_props())
					Field.spawn(hitbox, spell:current_tile())
				else
					spell:delete()
				end
			end)
			do_once = false
		end
		self:attack_tile()
	end

	spell.on_attack_func = function(self, other)
		other:set_health(math.max(1, other:health() - math.ceil(other:max_health() * 0.01)))
	end

	spell.on_delete_func = function(self)
		self:get_tile(self:facing(), 1):set_state(TileState.SpikesLDR)
		self:erase()
	end

	Resources.play_audio(AUDIO)

	Field.spawn(spell, spawn_tile)
end

---@param custom_state CustomTileState
function tile_state_init(custom_state)
	custom_state.on_entity_enter_func = function(self, entity)
		if not Character.from(entity) and not Obstacle.from(entity) then
			return
		end
		try_hit(entity)
	end

	custom_state.on_update_func = function(self, tile)
		tile:find_spells(function(spell)
			local hit_props = spell:copy_hit_props()
			if hit_props.element == Element.Break then
				tile:get_tile(Direction.Up, 1):set_state(TileState.SpikesLDR)
				tile:get_tile(Direction.Down, 1):set_state(TileState.SpikesLDR)
				create_attack(spell, spell:current_tile())
				spell:current_tile():set_state(TileState.Normal)
			end

			return false
		end)
	end
end
