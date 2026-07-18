local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.field_math
local FieldMath = require("dev.konstinople.library.field_math")

local CANNON_TEXTURE = Resources.load_texture("markcan.png")
local CANNON_ANIM_PATH = "markcan.animation"
local CANNON_SFX = bn_assets.load_audio("canguard.ogg")

local CURSOR_TEXTURE = bn_assets.load_texture("canguard_cursor.png")
local CURSOR_ANIM_PATH = bn_assets.fetch_animation_path("canguard_cursor.animation")
local CURSOR_SFX = bn_assets.load_audio("cursor_lockon.ogg")

local EXPLOSION_TEXTURE = bn_assets.load_texture("small_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("small_explosion.animation")

---@param tile Tile
local function spawn_explosion(tile)
	local explosion = Artifact.new()
	explosion:set_texture(EXPLOSION_TEXTURE)
	explosion:set_never_flip()
	explosion:set_layer(-3)
	explosion:set_elevation(16)

	local animation = explosion:animation()
	animation:load(EXPLOSION_ANIM_PATH)
	animation:set_state("DEFAULT")

	animation:on_complete(function()
		explosion:delete()
	end)

	Field.spawn(explosion, tile)
end

local function facing_multiplier(entity)
	if entity:facing() == Direction.Left then
		return -1
	end
	return 1
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_IDLE")
	action:set_lockout(ActionLockout.new_sequence())

	action.on_execute_func = function()
		local anim = user:animation()
		anim:set_playback(Playback.Loop)

		-- build and spawn cursor

		local cursor = Spell.new(user:team())
		cursor:set_texture(CURSOR_TEXTURE)
		cursor:set_elevation(-16)

		local cursor_anim = cursor:animation()
		cursor_anim:load(CURSOR_ANIM_PATH)
		cursor_anim:set_state("DEFAULT")
		cursor_anim:set_playback(Playback.Loop)

		local start_tile = user:current_tile()
		local tile_x = start_tile:x()
		local tile_y = Field.height() // 2
		Field.spawn(cursor, tile_x, tile_y)

		action:on_end(function()
			cursor:delete()
		end)

		-- scan for enemies

		cursor:set_hit_props(
			HitProps.new(0, Hit.Paralyze | Hit.PierceInvis | Hit.NoCounter, Element.None)
		)

		local scan_step = action:create_step()
		local time = -3
		local cols_scanned = 0
		scan_step.on_update_func = function()
			-- resolve offset
			local angle_dir = -1

			if cols_scanned % 2 == 1 then
				angle_dir = 1
			end

			local angle = angle_dir * math.pi * (time - 7) / 15

			local CENTER_X_OFFSET = -74
			local dist = Tile:width() - CENTER_X_OFFSET
			local offset_x = math.cos(angle) * dist + CENTER_X_OFFSET + cols_scanned * Tile:width()
			local offset_y = math.sin(angle) * dist

			offset_x = offset_x * facing_multiplier(user)
			cursor:set_offset(offset_x, offset_y)

			-- attack tiles
			local global_x, global_y = FieldMath.local_to_global(start_tile, offset_x, offset_y)
			local tile = FieldMath.global_to_tile(global_x, global_y)

			if tile then
				local has_enemy = false

				tile:find_characters(function(enemy)
					if not enemy:is_team(user) and enemy:hittable() then
						has_enemy = true
					end
					return false
				end)

				if has_enemy then
					cursor:attack_tile(tile)
				end
			end

			-- advance time
			time = time + 1

			if time < 17 then
				return
			end

			time = 0
			cols_scanned = cols_scanned + 1

			if cols_scanned >= 3 then
				action:end_action()
			end
		end

		local time = 0
		local attack_delay_step = action:create_step()
		attack_delay_step.on_update_func = function()
			time = time + 1
			if time >= 6 then
				attack_delay_step:complete_step()
			end
		end

		local attack_step = action:create_step()
		attack_step.on_update_func = function()
			attack_step.on_update_func = nil

			user:set_counterable(true)

			anim:set_state("CHARACTER_SHOOT", { { 1, 9 }, { 3, 2 }, { 2, 15 } })

			local attachment = action:create_attachment("BUSTER")
			attachment:sprite():set_texture(CANNON_TEXTURE)

			local cannon_anim = attachment:animation()
			cannon_anim:load(CANNON_ANIM_PATH)
			cannon_anim:set_state("DEFAULT")

			cannon_anim:on_frame(4, function()
				user:set_offset(-4 * facing_multiplier(user), 0)
			end)

			cannon_anim:on_frame(5, function()
				user:set_offset(-5 * facing_multiplier(user), 0)
			end)

			cannon_anim:on_frame(6, function()
				user:set_offset(-6 * facing_multiplier(user), 0)
			end)

			cannon_anim:on_frame(7, function()
				user:set_offset(-8 * facing_multiplier(user), 0)
			end)

			cannon_anim:on_frame(5, function()
				user:set_counterable(false)

				local hit_props = HitProps.from_card(props, user:context())
				hit_props.flags = hit_props.flags & ~Hit.PierceInvis
				cursor:set_hit_props(hit_props)

				cursor.on_collision_func = function()
					spawn_explosion(cursor:current_tile())
				end

				Resources.play_audio(CANNON_SFX)
				cursor:attack_tile()
			end)

			cannon_anim:on_complete(function()
				attack_step:complete_step()
				anim:set_state("CHARACTER_IDLE")
				action:remove_attachment(attachment)
				cursor:delete()
				user:set_offset(0, 0)
			end)
		end

		local time = 0
		local endlag_step = action:create_step()
		endlag_step.on_update_func = function()
			time = time + 1
			if time >= 4 then
				endlag_step:complete_step()
			end
		end

		cursor.on_collision_func = function(_, other)
			scan_step:complete_step()

			Resources.play_audio(CURSOR_SFX)

			other:current_tile():add_entity(cursor)
			cursor:set_offset(0, 0)
			cursor_anim:set_state("LOCK_ON")
		end
	end

	action.on_action_end_func = function()
		user:set_offset(0, 0)
		user:set_counterable(false)
	end

	return action
end
