---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

---@type dev.konstinople.library.sword
local SwordLib = require("dev.konstinople.library.sword")

local sword = SwordLib.new_sword()
sword:set_frame_data({ { 1, 2 }, { 2, 2 }, { 2, 28 } })
sword:use_hand()

local SLASH_TEXTURE = bn_assets.load_texture("navi_flashman.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("navi_flashman.animation")
local AUDIO = bn_assets.load_audio("shock.ogg")


---@param user Entity
function card_init(user, props)
	return sword:create_action(user, function()
		spawn_artifact(user, "SPARK_ARM_ATTACK_LOOP")
		create_spell(user, props, 1, -1)
		create_spell(user, props, 1, 0)
		create_spell(user, props, 2, 0)
		create_spell(user, props, 1, 1)

		Resources.play_audio(AUDIO)
	end)
end

---@param user Entity
function create_spell(user, props, x_offset, y_offset)
	local h_tile = user:get_tile(user:facing(), x_offset)
	if not h_tile then return end
	local tile = h_tile:get_tile(Direction.Down, y_offset)

	if not tile then
		return
	end

	local spell = Spell.new(user:team())
	spell:set_facing(user:facing())
	spell:set_hit_props(
		HitProps.from_card(
			props,
			user:context(),
			Drag.None
		)
	)

	spell.on_update_func = function()
		spell:attack_tile()
		spell:delete()
	end

	Field.spawn(spell, tile)
end

---@param user Entity
function spawn_artifact(user, state)
	local tile = user:get_tile(user:facing(), 1)
	if not tile then return end

	-- using spell to avoid weird time freeze quirks
	local fx = Spell.new()
	fx:set_facing(user:facing())
	local anim = fx:animation()
	fx:set_texture(SLASH_TEXTURE)
	anim:load(SLASH_ANIM_PATH)
	anim:set_state(state)
	anim:on_complete(function()
		fx:erase()
	end)

	Field.spawn(fx, tile)
end
