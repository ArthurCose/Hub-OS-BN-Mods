---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")


local ATTACK_SFX = bn_assets.load_audio("firehit4.ogg")

local ATTACKS_TEXTURE = Resources.load_texture("battle.png")
local ATTACKS_ANIM_PATH = "battle.animation"

local BLAST_HURRICANE_SFX = bn_assets.load_audio("tornado.ogg")

local EXPLOSION_TEXTURE = bn_assets.load_texture("spell_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("spell_explosion.animation")
local EXPLOSION_SFX = bn_assets.load_audio("explosion_defeatedboss.ogg")

---@param tile Tile
local function spawn_explosion(tile)
	local explosion = Artifact.new()
	explosion:set_texture(EXPLOSION_TEXTURE)

	local anim = explosion:animation()
	anim:load(EXPLOSION_ANIM_PATH)
	anim:set_state("DEFAULT")
	anim:on_complete(function()
		explosion:delete()
	end)

	Field.spawn(explosion, tile)

	Resources.play_audio(EXPLOSION_SFX)

	return explosion
end

---@param entity Entity
---@param tile Tile
local function spawn_hit_fx(entity, tile)
	local hit_fx = bn_assets.HitParticle.new("FIRE")
	hit_fx:set_offset(
		math.random(-24, 24),
		math.random(-entity:height(), 0)
	)

	Field.spawn(hit_fx, tile)
end

---@param anim Animation
---@param state string
---@param times number
---@param callback fun()
local function loop_state(anim, state, times, callback)
	anim:set_state(state)
	anim:set_playback(Playback.Loop)
	anim:on_complete(function()
		times = times - 1

		if times > 0 then
			return
		end

		callback()
	end)
end

---@param user Entity
---@param hit_props HitProps
---@param tile Tile?
---@param loops number
local function attempt_fireball(user, hit_props, tile, loops)
	if not tile then return end

	local fireball = Spell.new(user:team())
	fireball:set_facing(user:facing())
	fireball:set_hit_props(hit_props)
	fireball:set_texture(ATTACKS_TEXTURE)

	local spell_anim = fireball:animation()
	local move = false
	spell_anim:load(ATTACKS_ANIM_PATH)

	loop_state(spell_anim, "BLANK", loops, function()
		Resources.play_audio(ATTACK_SFX)
		spell_anim:set_state("FLARE_BOMB_HORI")
		spell_anim:set_playback(Playback.Loop)
		move = true
	end)

	fireball.on_update_func = function()
		if move then
			fireball:attack_tile()
			if not fireball:is_sliding() then
				local next_tile = fireball:get_tile(fireball:facing(), 1)

				if not next_tile then
					fireball:erase()
					return
				end

				fireball:slide(next_tile, 6)
			end
		end
	end

	fireball.on_collision_func = function(_, other)
		spawn_hit_fx(other, fireball:current_tile())
		fireball:erase()
	end

	Field.spawn(fireball, tile)
end

---@param player Entity
function player_init(player)
	player:set_height(65.0)
	player:load_animation("battle.animation")
	player:set_texture(Resources.load_texture("battle.png"))
	player:ignore_hole_tiles(true)

	-- Fire +20
	player:add_aux_prop(
		AuxProp.new()
		:require_card_primary_element(Element.Fire)
		:increase_card_damage(20)
	)

	player:set_charge_position(2, -38)

	EmotionsLib.implement_supported_full(player)

	local special_cooldown = 0

	player.on_update_func = function()
		if special_cooldown > 0 then
			special_cooldown = special_cooldown - 1
		end
	end

	player.normal_attack_func = function(self)
		return Buster.new(self, false, player:attack_level())
	end

	local charge_timing = { 90, 85, 80, 75, 70 }
	player.calculate_charge_time_func = function()
		return charge_timing[player:charge_level()] or charge_timing[#charge_timing]
	end

	player.charged_attack_func = function()
		local action = Action.new(player, "AIR_BOMBER")

		local facing = player:facing()
		local function blast_expl(spawn_tile)
			local spell = Spell.new(player:team())
			spell:set_facing(facing)
			spell:set_tile_highlight(Highlight.Solid)

			spell:set_hit_props(HitProps.new(
				20 * math.min(player:attack_level(), 5) + 60,
				Hit.Flinch | Hit.Flash,
				Element.Fire,
				player:context()
			))

			spell.on_spawn_func = function()
				local explosion = spawn_explosion(spell:current_tile())
				explosion:set_elevation(24)
			end

			local time = 0
			spell.on_update_func = function()
				spell:attack_tile()

				-- travel 1 tile every 10f
				time = time + 1

				if time < 10 then
					return
				end

				time = 0

				local next_tile = spell:get_tile(spell:facing(), 1)

				if not next_tile then
					spell:delete()
					return
				end

				-- move to the next tile
				spell:teleport(next_tile)

				-- spawn explosion
				local explosion = spawn_explosion(next_tile)
				explosion:set_elevation(24)
			end

			spell.on_collision_func = function(self, other)
				spawn_hit_fx(other, spell:current_tile())
				self:delete()
			end

			Field.spawn(spell, spawn_tile)
		end

		action.on_execute_func = function()
			player:set_counterable(true)
		end

		action:on_anim_frame(7, function()
			player:set_counterable(false)
			blast_expl(player:get_tile(player:facing(), 1))
		end)

		action.on_action_end_func = function()
			player:set_counterable(false)
		end

		return action
	end

	player.calculate_card_charge_time_func = function(self, card_properties)
		if not card_properties.time_freeze and card_properties.element == Element.Fire and card_properties.can_boost then
			return 90
		end
	end

	player.charged_card_func = function()
		local action = Action.new(player)
		action:set_lockout(ActionLockout.new_sequence())

		action.on_execute_func = function()
			player:set_counterable(true)
		end

		local animation = player:animation()

		local windup_step = action:create_step()
		windup_step.on_update_func = function()
			windup_step.on_update_func = nil

			animation:set_state("BLAST_FIRE")
			animation:set_playback(Playback.Loop)

			animation:on_complete(function()
				loop_state(animation, "CHARACTER_FIRE_CHARGE", 2, function()
					windup_step:complete_step()
				end)
			end)
		end

		local attack_step = action:create_step()
		attack_step.on_update_func = function()
			attack_step.on_update_func = nil

			player:set_counterable(false)

			loop_state(animation, "BLAST_FIRE_LOOP", 5, function()
				attack_step:complete_step()
			end)

			-- find tiles to spawn fireballs on
			local current_y = player:current_tile():y()
			local main_tile
			local tiles = Field.find_tiles(function(tile)
				if tile:is_edge() or not tile:get_tile(player:facing_away(), 1):is_edge() then
					return false
				end

				if tile:y() == current_y then
					main_tile = tile
					return false
				end

				return true
			end)

			local hit_props = HitProps.new(
				30 * math.min(player:attack_level(), 5) + 70,
				Hit.Flinch | Hit.Flash,
				Element.Fire,
				player:context()
			)

			-- spawn main fire ball
			attempt_fireball(player, hit_props, main_tile:get_tile(player:facing_away(), 1), 1)

			-- spawn fireballs on other rows
			local total_fireballs = 1

			while #tiles > 0 do
				total_fireballs = total_fireballs + 1

				local rng = math.random(#tiles)
				local tile = table.remove(tiles, rng)
				local spawn_tile = tile:get_tile(player:facing_away(), 1)
				attempt_fireball(player, hit_props, spawn_tile, total_fireballs)
			end
		end

		action.on_action_end_func = function()
			player:set_counterable(false)
		end

		return action
	end

	player.special_attack_func = function()
		if special_cooldown > 0 then
			local action = Action.new(player)
			action:set_lockout(ActionLockout.new_sequence())
			return action
		end

		special_cooldown = 480

		local action = Action.new(player, "CHARACTER_SPECIAL_CHARGE_LOOP")
		action:set_lockout(ActionLockout.new_sequence())

		action.on_execute_func = function()
			local anim = player:animation()
			anim:set_playback(Playback.Loop)

			player:set_counterable(true)
		end

		local WINDUP = 24
		local END_LAG = 10

		local windup_step = action:create_step()
		local start_step = action:create_step()
		local wait_step = action:create_step()
		local lag_step = action:create_step()
		local finish_step = action:create_step()

		local active_spells = 0

		---@param hit_props HitProps?
		local function spawn_at(tile, state, hit_props)
			if not tile then return end

			local spell = Spell.new(player:team())
			spell:set_facing(player:facing())

			if hit_props then
				spell:set_tile_highlight(Highlight.Solid)
				spell:set_hit_props(hit_props)
			end

			spell:set_texture(ATTACKS_TEXTURE)

			local anim = spell:animation()
			anim:load(ATTACKS_ANIM_PATH)
			anim:set_state(state)
			anim:set_playback(Playback.Loop)

			spell.on_spawn_func = function()
				Resources.play_audio(BLAST_HURRICANE_SFX)
			end

			local frames = 0
			local hits = 0
			spell.on_update_func = function()
				if frames % 10 == 0 then
					if hits >= 3 then
						spell:erase()
						return
					end

					spell:attack_tile()

					hits = hits + 1
				end

				frames = frames + 1
			end

			spell:on_erase(function()
				active_spells = active_spells - 1
			end)

			spell.on_collision_func = function(_, entity)
				spawn_hit_fx(entity, spell:current_tile())
			end

			Field.spawn(spell, tile)
			active_spells = active_spells + 1
		end

		local windup_frames = 0
		windup_step.on_update_func = function()
			windup_frames = windup_frames + 1
			if windup_frames >= WINDUP then
				windup_step:complete_step()
			end
		end

		start_step.on_update_func = function()
			start_step.on_update_func = nil

			player:set_counterable(false)

			local anim = player:animation()
			anim:set_state("BLAST_HURRICANE")
			anim:set_playback(Playback.Loop)

			local hit_props = HitProps.new(
				10 * math.min(player:attack_level(), 5) + 10,
				Hit.Flinch | Hit.Hit2,
				Element.Fire,
				Element.Wind,
				player:context()
			)

			local facing = player:facing()
			local front1 = player:get_tile(facing, 1)
			local front2 = player:get_tile(facing, 2)
			local front3 = player:get_tile(facing, 3)

			spawn_at(player:current_tile(), "TORNADO_START")

			-- attack the panel in front
			spawn_at(front1, "TORNADO_MAIN", hit_props)

			-- attack the panel 2 ahead
			spawn_at(front2, "TORNADO_MAIN", hit_props)

			-- attack the panel 3 ahead
			spawn_at(front3, "TORNADO_MAIN", hit_props)

			start_step:complete_step()
		end

		wait_step.on_update_func = function()
			if active_spells == 0 then
				wait_step:complete_step()
			end
		end

		local lag_frames = 0
		lag_step.on_update_func = function()
			lag_frames = lag_frames + 1
			if lag_frames >= END_LAG then
				lag_step:complete_step()
			end
		end

		finish_step.on_update_func = function()
			finish_step:complete_step()
		end

		action.on_action_end_func = function()
			player:set_counterable(false)
		end

		return action
	end
end
