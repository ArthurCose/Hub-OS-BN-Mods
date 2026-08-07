local bn_assets = require("BattleNetwork.Assets")

---@type SwordLib
local SwordLib = require("dev.konstinople.library.sword")

local sword = SwordLib.new_sword()
sword:set_frame_data(
	{
		{ 1, 3}, { 2, 1}, { 3, 1 }, { 4, 4 }, { 4, 1 }
	}
)
sword:set_default_blade_texture(bn_assets.load_texture("sword_blades.png"))
sword:set_default_blade_animation_path(bn_assets.fetch_animation_path("sword_blades.animation"))

local SLASH_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")
local AUDIO = Resources.load_audio("swrd.ogg")
local LIFE = bn_assets.load_audio("lifesword.ogg")

---@param user Entity
function card_init(user, props)
		
	local action = Action.new(user, "CHARACTER_IDLE")

	action:override_animation_frames({ { 1, 2 } })

	local tile = user:get_tile(user:facing(), 1)

	if tile == nil then return action end
	action:set_lockout(ActionLockout.new_sequence()) --Sequence lockout required to use steps & avoid issues with idle		
		sword:create_action_step(action, function()
		
		
		spawn_artifact(user, "DEFAULT")
		create_spell(user, props, 1, 0, false)

		Resources.play_audio(AUDIO)
		end)
		
		sword:create_action_step(action, function()
		
		
		spawn_artifact(user, "LONG")
		create_spell(user, props, 1, 0, false)
		create_spell(user, props, 2, 0, false)

		Resources.play_audio(AUDIO)
		end)

		sword:create_action_step(action, function()

		
		spawn_artifact(user, "WIDE")
		create_spell(user, props, 1, 1, false)
		create_spell(user, props, 1, 0, false)
		create_spell(user, props, 1, -1, false)

		Resources.play_audio(AUDIO)
	end)
		
	return action	
end

---@param user Entity
function create_spell(user, props, x_offset, y_offset, flash)
	local h_tile = user:get_tile(user:facing(), x_offset)
	if not h_tile then return end
	local tile = h_tile:get_tile(Direction.Down, y_offset)

	if not tile then
		return
	end

	local spell = Spell.new(user:team())
	spell:set_facing(user:facing())

	local props = HitProps.from_card(props, user:context(), Drag.none)
	if not flash then
		props.flags = props.flags & ~Hit.Flash
	end
    spell:set_hit_props(props)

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
