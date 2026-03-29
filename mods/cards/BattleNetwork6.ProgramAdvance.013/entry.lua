local bn_helpers = require("BattleNetwork.Assets")

local BUSTER_TEXTURE = bn_helpers.load_texture("bn6_cornshot_buster.png")
local BUSTER_ANIM_PATH = bn_helpers.fetch_animation_path("bn6_cornshot_buster.animation")

local EXPLOSION_TEXTURE = bn_helpers.load_texture("explosion_energy_bomb.png")
local EXPLOSION_ANIM_PATH = bn_helpers.fetch_animation_path("explosion_energy_bomb.animation")

local AUDIO = bn_helpers.load_audio("circusman_clap.ogg")
local EXPLOSION_AUDIO = bn_helpers.load_audio("explosion_defeatedboss.ogg")

---@param hit_props HitProps
---@param team Team
---@param facing Direction
---@param spawn_tile Tile?
local function spawn_explosion(action, team, facing, hit_props, spawn_tile, can_spread, directions, targets)
	if not spawn_tile then return end

	-- start invisible
	local explosion = Spell.new(team)
	explosion:set_facing(facing)
	explosion:set_hit_props(hit_props)

	-- attack on the first frame
	explosion.on_spawn_func = function()
		local fx = Artifact.new()
		local anim = fx:animation()

		fx:set_texture(EXPLOSION_TEXTURE)
		anim:load(EXPLOSION_ANIM_PATH)

		anim:set_state("CORN")

		anim:on_complete(function()
			fx:erase()
		end)

		Field.spawn(fx, spawn_tile)

		spawn_tile:set_state(TileState.Grass)

		explosion:attack_tile()
	end

	local time = 0
	local max_time = 16

	if can_spread == true then max_time = 195 end

	local has_collided = false

	local away = Direction.reverse(facing)

	if directions == nil then
		directions = {
			away,
			facing,
			Direction.Up,
			Direction.Down,
			Direction.join(Direction.Up, away),
			Direction.join(Direction.Up, facing),
			Direction.join(Direction.Down, away),
			Direction.join(Direction.Down, facing),
		}

		local i = #directions
		while i > 1 do
			local check = spawn_tile:get_tile(directions[i], 1)

			if check == nil or check:is_edge() then
				table.remove(directions, i)
			end

			i = i - 1
		end
	end

	if targets == nil then
		targets = Field.find_characters(function(char)
			if char:team() == team then return false end

			local tile = char:current_tile()

			if tile:is_edge() then return false end

			if math.abs(tile:x() - spawn_tile:x()) > 1 then return false end
			if math.abs(tile:y() - spawn_tile:y()) > 1 then return false end

			return true
		end)
	end

	local target;

	explosion.on_update_func = function(self)
		time = time + 1

		if time == max_time then
			if action ~= nil then action:end_action() end

			self:erase()

			return
		end

		if time == 2 then
			if has_collided and can_spread ~= true then
				-- delete if we didn't hit anything on the first frame
				explosion:delete()
			end
		elseif time % 13 == 0 and can_spread ~= false then
			Resources.play_audio(EXPLOSION_AUDIO)

			local chance = math.random(1, 16)
			if #targets > 0 then
				target = targets[math.random(1, #targets)]
			end

			local next_tile

			if chance <= 6 and target ~= nil then
				next_tile = target:current_tile()
			else
				local dir = directions[math.random(1, #directions)]
				next_tile = spawn_tile:get_tile(dir, 1)
			end

			spawn_explosion(nil, team, facing, hit_props, next_tile, false, directions, targets)
		elseif time == 15 then
			-- attack again after attempting to spread explosions
			explosion:attack_tile()
		end
	end

	explosion.on_attack_func = function()
		Resources.play_audio(EXPLOSION_AUDIO)
	end

	-- spawn the explosion
	Field.spawn(explosion, spawn_tile)

	return true
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_SHOOT")
	action:set_lockout(ActionLockout.new_sequence())

	local frame_override_list = {
		{ 1, 10 },
		{ 2, 2 },
		{ 3, 4 },
		{ 4, 18 }
	}

	local timer = 0

	local step = action:create_step()
	step.on_update_func = function()
		timer = timer + 1
	end

	local query_char = function(character)
		if character:team() == user:team() then return false end
		return true
	end

	local query_obst = function(obstacle)
		if obstacle:team() == user:team() then return false end
		return true
	end

	action:override_animation_frames(frame_override_list)

	action.on_execute_func = function(self, user)
		local facing = user:facing()

		user:set_counterable(true)

		-- create attachment
		local buster = self:create_attachment("BUSTER")
		local buster_sprite = buster:sprite()

		buster_sprite:set_texture(BUSTER_TEXTURE)
		buster_sprite:set_layer(-1)
		buster_sprite:use_root_shader()

		local buster_anim = buster:animation()
		buster_anim:load(BUSTER_ANIM_PATH)
		buster_anim:set_state("DEFAULT")

		self:on_anim_frame(2, function()
			-- play a sound to indicate the attack.
			Resources.play_audio(AUDIO)

			-- No longer counterable.
			user:set_counterable(false)

			-- create the attack itself
			local hit_props = HitProps.from_card(
				props,
				user:context(),
				Drag.None
			)

			-- obtain tile to spawn the attack on and spawn it using the field
			local spawn_tile = user:get_tile(facing, 1)
			if #spawn_tile:find_characters(query_char) == 0 and #spawn_tile:find_obstacles(query_obst) == 0 then
				spawn_tile = user:get_tile(facing, 2)
			end

			if spawn_tile == nil or spawn_tile:is_edge() then
				action:end_action()
				return
			end

			local spell = spawn_explosion(action, user:team(), facing, hit_props, spawn_tile, true)

			if spell == nil then
				action:end_action()
				return
			end
		end)

		self:on_anim_frame(3, function()
			Field.shake(6, 190)
		end)
	end

	action.on_action_end_func = function()
		user:set_counterable(false)
	end

	return action
end
