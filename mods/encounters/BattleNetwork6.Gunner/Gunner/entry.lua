---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"

local CURSOR_TEXTURE = bn_assets.load_texture("gunner_cursor.png")
local CURSOR_ANIM_PATH = bn_assets.fetch_animation_path("gunner_cursor.animation")
local CURSOR_SPAWN_SFX = bn_assets.load_audio("magnum_cursor.ogg")
local LOCK_ON_SFX = bn_assets.load_audio("cursor_lockon.ogg")

local SHOT_TEXTURE = bn_assets.load_texture("gunner_shot_burst.png")
local SHOT_ANIM_PATH = bn_assets.fetch_animation_path("gunner_shot_burst.animation")
local SHOT_SFX = bn_assets.load_audio("gunner_shot.ogg")

local FLARE_TEXTURE = bn_assets.load_texture("buster_flare.png")
local FLARE_ANIM_PATH = bn_assets.fetch_animation_path("buster_flare.animation")

---@param gunner Entity
---@param tile Tile
local function attack_tile(gunner, damage, tile)
	Resources.play_audio(SHOT_SFX)

	local hitbox = Hitbox.new(gunner:team())
	hitbox:set_hit_props(HitProps.new(
		damage,
		Hit.Flinch | Hit.PierceGround,
		Element.Cursor,
		gunner:context()
	))

	if tile:is_walkable() then
		local fx = Artifact.new()
		fx:set_texture(SHOT_TEXTURE)
		fx:set_facing(gunner:facing())

		local anim = fx:animation()
		anim:load(SHOT_ANIM_PATH)
		anim:set_state("DEFAULT")
		fx:sprite():set_layer(-2)
		anim:on_complete(function()
			fx:erase()
		end)

		Field.spawn(fx, tile)
	end

	Field.spawn(hitbox, tile)
end

---@param gunner Entity
---@param gunner_data BattleNetwork6.Gunner._GunnerData
---@param callback fun()
local function create_cursor(gunner, gunner_data, callback)
	Resources.play_audio(CURSOR_SPAWN_SFX)

	local spell = Spell.new(gunner:team())
	spell:set_facing(gunner:facing())
	spell:set_elevation(12)
	spell:set_texture(CURSOR_TEXTURE)
	spell:sprite():set_layer(-1)

	local anim = spell:animation()
	anim:load(CURSOR_ANIM_PATH)
	anim:set_state("SEEK")
	anim:set_playback(Playback.Loop)

	local enemy_spotted = false
	spell.on_update_func = function()
		if gunner:deleted() then
			spell:delete()
			return
		end

		local current_tile = spell:current_tile()

		current_tile:find_characters(function(entity)
			if entity:hittable() and not entity:is_team(gunner) then
				enemy_spotted = true
			end
			return false
		end)

		if spell:is_moving() then
			return
		end

		if enemy_spotted then
			-- switch to lock on logic
			Resources.play_audio(LOCK_ON_SFX)

			anim:set_state("LOCK")
			anim:set_playback(Playback.Loop)

			local remaining_time = gunner_data.cursor_lock_on_time
			spell.on_update_func = function()
				if gunner:deleted() then
					spell:delete()
				end

				if remaining_time > 0 then
					remaining_time = remaining_time - 1
					return
				end

				spell:delete()
				callback()
			end

			return
		end

		local next_tile = spell:get_tile(spell:facing(), 1)

		if not next_tile then
			gunner:animation():set_state("IDLE")
			spell:delete()
			return
		end

		if gunner_data.cursor_bounces then
			if
					next_tile:is_edge() or
					next_tile:team() == Team.Other or
					(spell:current_tile():team() ~= gunner:team() and next_tile:team() == gunner:team())
			then
				spell:set_facing(spell:facing_away())
				next_tile = spell:get_tile(spell:facing(), 1)
			end
		end

		spell:slide(next_tile, gunner_data.cursor_slide_time)
	end

	return spell
end

local function can_target_tile(gunner, tile)
	return not tile:is_edge() and not gunner:is_team(tile:team())
end

---@param gunner Entity
---@param x number
---@param y number
local function spawn_flare(gunner, x, y)
	local spell = Spell.new()
	spell:set_layer(-2)
	spell:set_texture(FLARE_TEXTURE)

	local anim = spell:animation()
	anim:load(FLARE_ANIM_PATH)
	anim:set_state("DEFAULT")
	anim:on_complete(function()
		spell:delete()
	end)

	if gunner:facing() == Direction.Left then
		x = -x
	end

	spell:set_offset(x, y)

	Field.spawn(spell, gunner:current_tile())
end

---@param gunner Entity
---@param gunner_data BattleNetwork6.Gunner._GunnerData
---@param target_tile Tile
local function create_attack_action(gunner, gunner_data, target_tile)
	local action = Action.new(gunner, "ATTACK")
	action:set_lockout(ActionLockout.new_sequence())

	local animation = gunner:animation()
	action.on_execute_func = function()
		animation:set_playback(Playback.Loop)

		local spawn_flare_a = function()
			spawn_flare(gunner, 19, -27)
		end
		local spawn_flare_b = function()
			spawn_flare(gunner, 22, -32)
		end

		spawn_flare_a()
		animation:on_complete(spawn_flare_a)
		animation:on_frame(6, spawn_flare_b)
	end

	local attack_step = action:create_step()
	local time = 0
	local remaining_shots = gunner_data.shots
	local direction = gunner:facing()
	attack_step.on_update_func = function()
		target_tile:set_highlight(Highlight.Flash)

		time = time + 1

		if time % 10 ~= 0 then
			return
		end

		attack_tile(gunner, gunner_data.attack, target_tile)

		if gunner_data.cursor_bounces then
			local next_tile = target_tile:get_tile(direction, 1)

			if not next_tile or not can_target_tile(gunner, next_tile) then
				direction = Direction.reverse(direction)
				next_tile = target_tile:get_tile(direction, 1)
			end

			if next_tile and can_target_tile(gunner, next_tile) then
				target_tile = next_tile
			end
		end

		remaining_shots = remaining_shots - 1

		if remaining_shots <= 0 then
			attack_step:complete_step()
		end
	end

	local pop_up_step = action:create_step()
	pop_up_step.on_update_func = function()
		pop_up_step.on_update_func = nil

		animation:set_state("ATTACK_END")
		animation:on_complete(function()
			animation:set_state("IDLE")
			pop_up_step:complete_step()
		end)
	end

	local endlag_step = action:create_step()
	local remaining_endlag = gunner_data.attack_endlag
	endlag_step.on_update_func = function()
		remaining_endlag = remaining_endlag - 1

		if remaining_endlag <= 0 then
			endlag_step:complete_step()
		end
	end

	return action
end

---@param character Entity
local function has_enemies_ahead(character)
	local current_tile = character:current_tile()
	local is_ahead

	if character:facing() == Direction.Left then
		is_ahead = function(o)
			local tile = o:current_tile()
			return tile:x() < current_tile:x() and tile:y() == current_tile:y()
		end
	else
		is_ahead = function(o)
			local tile = o:current_tile()
			return tile:x() > current_tile:x() and tile:y() == current_tile:y()
		end
	end

	local enemies_ahead = false

	Field.find_characters(function(o)
		if o:hittable() and not o:is_team(character:team()) and is_ahead(o) then
			enemies_ahead = true
		end
		return false
	end)

	return enemies_ahead
end

---@param gunner Entity
---@param gunner_data BattleNetwork6.Gunner._GunnerData
local function create_search_action(gunner, gunner_data)
	local action = Action.new(gunner, "START_SEARCH")
	action:set_lockout(ActionLockout.new_sequence())

	local animation = gunner:animation()

	local animate_step = action:create_step()
	animate_step.on_update_func = function()
		animate_step.on_update_func = nil
		animation:on_complete(function()
			animate_step:complete_step()
		end)
	end

	local spawn_cursor_step = action:create_step()
	local cursor

	if gunner_data.cursor_bounces then
		spawn_cursor_step.on_update_func = function()
			spawn_cursor_step:complete_step()

			local cursor_tile = gunner:get_tile(gunner:facing(), 1)

			while cursor_tile do
				if cursor_tile and can_target_tile(gunner, cursor_tile) then
					cursor = create_cursor(gunner, gunner_data, function()
						action:end_action()

						local attack_action = create_attack_action(gunner, gunner_data, cursor:current_tile())
						gunner:queue_action(attack_action)
					end)

					Field.spawn(cursor, cursor_tile)
					break
				end

				cursor_tile = cursor_tile:get_tile(gunner:facing(), 1)
			end
		end
	else
		spawn_cursor_step.on_update_func = function()
			spawn_cursor_step:complete_step()

			cursor = create_cursor(gunner, gunner_data, function()
				action:end_action()

				local attack_action = create_attack_action(gunner, gunner_data, cursor:current_tile())
				gunner:queue_action(attack_action)
			end)

			Field.spawn(cursor, gunner:current_tile())
		end
	end

	local cursor_despawn_step = action:create_step()
	local complete_animation_step = action:create_step()
	cursor_despawn_step.on_update_func = function()
		if not cursor or cursor:deleted() then
			cursor_despawn_step:complete_step()

			animation:set_state("ATTACK_END")
			animation:on_complete(function()
				complete_animation_step:complete_step()
			end)
		end
	end

	local component = gunner:create_component(Lifetime.Battle)
	component.on_update_func = function()
		if cursor and gunner:is_inactionable() then
			cursor:delete()
			component:eject()
			spawn_cursor_step:complete_step()
		end
	end

	action.on_action_end_func = function()
		component:eject()
	end

	return action
end

---@param gunner Entity
---@param gunner_data BattleNetwork6.Gunner._GunnerData
local function create_v2_search_action(gunner, gunner_data)
	local action = Action.new(gunner, "START_SEARCH")
	action:set_lockout(ActionLockout.new_sequence())

	local animation = gunner:animation()

	local animate_step = action:create_step()
	animate_step.on_update_func = function()
		animate_step.on_update_func = nil
		animation:on_complete(function()
			animate_step:complete_step()
		end)
	end


	return action
end

---@class BattleNetwork6.Gunner._GunnerData
---@field attack number
---@field shots number
---@field attack_endlag number
---@field cursor_slide_time number
---@field cursor_lock_on_time number
---@field cursor_bounces boolean?
---@field cracks boolean?

---@param gunner Entity
function character_init(gunner)
	gunner:set_height(48)
	gunner:set_texture(TEXTURE)

	---@type BattleNetwork6.Gunner._GunnerData
	local gunner_data

	local rank = gunner:rank()
	if rank == Rank.V1 then
		gunner:set_name("Gunner")
		gunner:set_health(60)
		gunner:set_palette(Resources.load_texture("v1.palette.png"))
		gunner_data = {
			attack = 10,
			shots = 3,
			attack_endlag = 16,
			cursor_slide_time = 13,
			cursor_lock_on_time = 24,
		}
	elseif rank == Rank.V2 then
		gunner:set_name("Shooter")
		gunner:hide_rank()
		gunner:set_health(140)
		gunner:set_palette(Resources.load_texture("v2.palette.png"))
		gunner_data = {
			attack = 30,
			shots = 5,
			attack_endlag = 16,
			cursor_slide_time = 30,
			cursor_lock_on_time = 24,
			cursor_bounces = true,
		}
	elseif rank == Rank.V3 then
		gunner:set_name("Sniper")
		gunner:hide_rank()
		gunner:set_health(220)
		gunner:set_palette(Resources.load_texture("v3.palette.png"))
		gunner_data = {
			attack = 50,
			shots = 3,
			attack_endlag = 6,
			cursor_slide_time = 10,
			cursor_lock_on_time = 12,
		}
	elseif rank == Rank.SP then
		-- made up values
		gunner:set_health(250)
		gunner:set_palette(Resources.load_texture("sp.palette.png"))
		gunner_data = {
			attack = 70,
			shots = 6,
			attack_endlag = 16,
			cursor_slide_time = 9,
			cursor_lock_on_time = 12,
			cursor_bounces = true,
		}
	elseif rank == Rank.Rare1 then
		gunner:set_health(180)
		gunner:set_palette(Resources.load_texture("rare1.palette.png"))
		gunner_data = {
			attack = 40,
			shots = 3,
			attack_endlag = 16,
			cursor_slide_time = 9,
			cursor_lock_on_time = 12,
			cracks = true,
		}
	elseif rank == Rank.Rare2 then
		gunner:set_health(250)
		gunner:set_palette(Resources.load_texture("rare2.palette.png"))
		gunner_data = {
			attack = 90,
			shots = 7,
			attack_endlag = 16,
			cursor_slide_time = 13,
			cursor_lock_on_time = 12,
			cursor_bounces = true,
			cracks = true,
		}
	end

	local anim = gunner:animation()
	anim:load(ANIM_PATH)
	anim:set_state("IDLE")

	-- defenses
	gunner:add_aux_prop(StandardEnemyAux.new())

	-- ai
	gunner.on_update_func = function()
		if gunner:has_actions() then
			return
		end

		if gunner_data.cursor_bounces or has_enemies_ahead(gunner) then
			local action = create_search_action(gunner, gunner_data)
			gunner:queue_action(action)
		end
	end
end
