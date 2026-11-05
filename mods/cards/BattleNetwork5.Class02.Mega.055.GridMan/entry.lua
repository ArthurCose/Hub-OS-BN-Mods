---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("gridman.png")
local NAVI_ANIM_PATH = _folder_path .. "gridman.animation"

local EXPLOSION_TEXTURE = bn_assets.load_texture("spell_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("spell_explosion.animation")

local RUN_SFX = bn_assets.load_audio("dragon1.ogg") -- might not be the right sound

---@param team Team
---@param hit_props HitProps
---@param tile Tile
local function spawn_explosion(team, hit_props, tile)
	local explosion = Spell.new(team)
	explosion:set_hit_props(hit_props)
	explosion:set_texture(EXPLOSION_TEXTURE)
	explosion:set_layer(-1)

	local animation = explosion:animation()
	animation:load(EXPLOSION_ANIM_PATH)
	animation:set_state("DEFAULT")
	animation:on_complete(function()
		explosion:delete()
	end)

	explosion:attack_tile(tile)

	Field.spawn(explosion, tile)
end

---@param action Action
local function spawn_goal(action)
	local user = action:owner()
	local facing = Direction.Right
	local x = 1

	if user:facing() ~= Direction.Left then
		facing = Direction.Left
		x = Field.width() - 2
	end

	local back_goal = Artifact.new()
	back_goal:set_facing(facing)
	back_goal:set_texture(NAVI_TEXTURE)
	back_goal:set_offset(0, Tile:height() * 2)

	local back_anim = back_goal:animation()
	back_anim:load(NAVI_ANIM_PATH)
	back_anim:set_state("GOAL")

	local front_goal = Artifact.new()
	front_goal:set_facing(facing)
	front_goal:set_texture(NAVI_TEXTURE)
	front_goal:set_offset(0, -Tile:height())
	front_goal:set_layer(-5)

	local front_anim = front_goal:animation()
	front_anim:load(NAVI_ANIM_PATH)
	front_anim:set_state("GOAL_FRONT")

	Field.spawn(back_goal, x, 0)
	Field.spawn(front_goal, x, 3)

	return function()
		front_goal:delete()
		back_goal:delete()
	end
end

---@param owner Entity
---@param tile Tile?
local function tile_contains_enemy(owner, tile)
	if not tile then
		return false
	end

	local has_enemy = false
	tile:find_characters(function(c)
		if c:hittable() and not c:is_team(owner) then
			has_enemy = true
		end

		return false
	end)

	return has_enemy
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	return ChipNaviLib.create_action(user, function(action, navi)
		-- decorate navi
		navi:set_texture(NAVI_TEXTURE)

		local navi_animation = navi:animation()
		navi_animation:load(NAVI_ANIM_PATH)

		-- hole panel check
		if not navi:current_tile():is_walkable() then
			return
		end

		-- add steps
		local delete_goals

		local init_step = action:create_step()
		init_step.on_update_func = function()
			init_step:complete_step()

			delete_goals = spawn_goal(action)
			action:on_end(delete_goals)

			navi_animation:set_state("TACKLE_START")
		end

		local prepare_step = action:create_step()
		local prepare_delay = 40
		prepare_step.on_update_func = function()
			prepare_delay = prepare_delay - 1

			if prepare_delay <= 0 then
				prepare_step:complete_step()

				navi_animation:set_state("DEATH_TOUCHDOWN")
				navi_animation:set_playback(Playback.Loop)

				Resources.play_audio(RUN_SFX)
			end
		end

		local run_step = action:create_step()
		local v_direction = Direction.Up
		local run_time = 2
		run_step.on_update_func = function()
			run_time = run_time + 1

			if run_time % 4 == 0 then
				local movement_offset = navi:movement_offset()

				if navi:facing() == Direction.Left then
					movement_offset.x = movement_offset.x - 20
				else
					movement_offset.x = movement_offset.x + 20
				end

				if v_direction == Direction.Up then
					movement_offset.y = movement_offset.y - 20
				end

				local particle = bn_assets.ParticlePoof.new("BIG")
				particle:set_offset(movement_offset.x, movement_offset.y)
				particle:set_layer(-5)
				Field.spawn(particle, navi:current_tile())
			end

			if navi:is_moving() then
				return
			end

			local current_tile = navi:current_tile()

			if not current_tile:is_walkable() or tile_contains_enemy(user, current_tile) then
				delete_goals()

				run_step:complete_step()
				return
			end

			local wall = navi:get_tile(v_direction, 1)

			if not wall or wall:is_edge() then
				v_direction = Direction.reverse(v_direction)
			end

			local movement_direction = Direction.join(navi:facing(), v_direction)
			local next_tile = navi:get_tile(movement_direction, 1)

			if next_tile and not next_tile:is_edge() then
				navi:slide(next_tile, 10)
				return
			end

			-- made it to the goal!

			-- spawn explosions
			local hit_props = HitProps.from_card(props, user:context())
			Field.find_tiles(function(tile)
				if not user:is_team(tile:team()) and not tile:is_edge() then
					spawn_explosion(user:team(), hit_props, tile)
				end

				return false
			end)

			navi:hide()

			-- delay to display explosions
			local end_timer = 30
			run_step.on_update_func = function()
				end_timer = end_timer - 1

				if end_timer <= 0 then
					run_step:complete_step()
					delete_goals()
				end
			end
		end
	end)
end
