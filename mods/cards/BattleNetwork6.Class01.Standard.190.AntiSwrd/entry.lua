local bn_assets = require("BattleNetwork.Assets")

---@type SwordLib
local SwordLib = require("dev.konstinople.library.sword")

local sword = SwordLib.new_sword()
sword:set_frame_data({ { 1, 6 }, { 2, 2 }, { 3, 2 }, { 4, 10 }, { 4, 1 } })
sword:set_default_blade_texture(bn_assets.load_texture("sword_blades.png"))
sword:set_default_blade_animation_path(bn_assets.fetch_animation_path("sword_blades.animation"))

local SLASH_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")
local AUDIO = bn_assets.load_audio("sword.ogg")

local function spawn_attack(user, hit_props)
	local spawn_tile = user:get_tile(user:facing(), 1)

	if not spawn_tile then
		return
	end

	local slash = Spell.new(user:team())
	slash:set_facing(user:facing())
	slash:set_hit_props(hit_props)

	slash:set_texture(SLASH_TEXTURE)

	local anim = slash:animation()

	anim:load(SLASH_ANIM_PATH)
	anim:set_state("SONIC")
	anim:set_playback(Playback.Loop)

	slash.on_update_func = function()
		local own_tile = slash:current_tile()

		for y = -1, 1 do
			slash:attack_tile(slash:get_tile(Direction.Up, y))
		end

		if slash:is_moving() then
			return
		end

		local next_tile = own_tile:get_tile(slash:facing(), 1)

		if not next_tile then
			slash:delete()
			return
		end

		slash:slide(next_tile, 4)
	end

	slash.on_collision_func = function()
		slash:delete()
	end

	Field.spawn(slash, spawn_tile)
end

---@param user Entity
---@param hit_props HitProps
local function poof_user(user, hit_props)
	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())

	sword:create_action_step(action, function()
		spawn_attack(user, hit_props)
		Resources.play_audio(AUDIO)
	end)

	sword:create_action_step(action, function()
		spawn_attack(user, hit_props)
		Resources.play_audio(AUDIO)
	end)

	sword:create_action_step(action, function()
		spawn_attack(user, hit_props)
		Resources.play_audio(AUDIO)
	end)

	return action
end

---@param user Entity
function card_init(user, props)
	local attack_hit_props = HitProps.from_card(props, user:context())

	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())

	action.on_execute_func = function()
		local antisword_rule = DefenseRule.new(DefensePriority.Trap, DefenseOrder.CollisionOnly)

		local has_blocked = false

		antisword_rule.defense_func = function(defense, _, _, hit_props)
			if defense:damage_blocked() then return end

			--Simulate cursor removing traps
			if hit_props.element == Element.Cursor or hit_props.secondary_element == Element.Cursor then
				user:remove_defense_rule(antisword_rule)
				return
			end

			-- Only trigger on Sword hit
			if hit_props.element ~= Element.Sword and hit_props.secondary_element ~= Element.Sword then
				return
			end

			-- Require damage to activate
			if hit_props.damage == 0 then return end

			defense:block_damage()

			if has_blocked then
				return
			end

			has_blocked = true

			local component = user:create_component(Lifetime.ActiveBattle)
			component.on_update_func = function()
				component:eject()

				user:remove_defense_rule(antisword_rule)
				user:apply_status(Hit.Invincible, 64)

				user:remove_status(Hit.Paralyze | Hit.Freeze)

				user:queue_action(poof_user(user, attack_hit_props))
			end
		end

		user:add_defense_rule(antisword_rule)
	end

	return action
end
