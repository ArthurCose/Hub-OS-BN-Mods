---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local lance_texture = bn_assets.load_texture("bn4_spell_lance.png")
local lance_anim_path = bn_assets.fetch_animation_path("bn4_spell_lance.animation")
local lance_audio = bn_assets.load_audio("sword.ogg")

function card_mutate(user, card_index)
	if Player.from(user) == nil then return end

	user:boost_augment("BattleNetwork.Bugs.CustomDamageBug", 1)
end

local function spawn_spell(tile, props, user)
	local spell = Spell.new(user:team())
	spell:set_facing(user:facing_away())
	spell:set_hit_props(
		HitProps.from_card(
			props,
			user:context(),
			Drag.new(tile:facing(), 1)
		)
	)

	spell:set_tile_highlight(Highlight.Solid)

	spell:sprite():set_texture(lance_texture)
	local spell_anim = spell:animation()
	spell_anim:load(lance_anim_path)
	spell_anim:set_state("DARK")

	local offset_x = 40
	local multiplier = -1

	if spell:facing() == Direction.Left then
		multiplier = 1
	end

	spell:set_offset(offset_x * multiplier, 0)

	local is_fade = false
	local fade_timer = 0
	local sprite_ref = spell:sprite()
	local flicker_count = 7
	spell:sprite():set_layer(-2)
	spell.on_update_func = function()
		if flicker_count == 0 then
			spell:erase()
			return
		end

		if is_fade == true then
			fade_timer = fade_timer + 1
			if fade_timer % 4 == 0 then
				sprite_ref:set_visible(not sprite_ref:visible())
				flicker_count = flicker_count - 1
			end
			return
		end

		if offset_x > 0 then
			offset_x = offset_x - 8
			spell:set_offset(offset_x * multiplier, 0)
		else
			is_fade = true
		end

		spell:attack_tile()
	end

	spell.on_attack_func = function()
		local particle = bn_assets.HitParticle.new("WOOD")
		particle:set_offset(
			math.random(-Tile:width() // 2, Tile:width() // 2),
			math.random(-16, 0)
		)

		Field.spawn(particle, spell:current_tile())
	end

	Field.spawn(spell, tile)
end

function card_init(user, props)
	local action = Action.new(user, "CHARACTER_IDLE")
	action:set_lockout(ActionLockout.new_async(40))

	action.on_execute_func = function()
		local x = Field.width() - 2

		local add_confusion = AuxProp.new()
				:require_hit_damage(Compare.GT, 50)
				:apply_status(Hit.Confuse, Hit.duration_for(Hit.Confuse, 1))

		user:add_aux_prop(add_confusion)

		if user:facing() == Direction.Left then
			x = 1
		end

		for y = 0, Field.height() - 1 do
			local tile = Field.tile_at(x, y)

			if tile and not tile:is_edge() then
				spawn_spell(tile, props, user)
			end
		end

		Resources.play_audio(lance_audio)
	end

	return action
end
