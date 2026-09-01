---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")


local ATTACK_SFX = bn_assets.load_audio("firehit4.ogg")

local ATTACKS_TEXTURE = Resources.load_texture("battle.png")
local ATTACKS_ANIM_PATH = "battle.animation"

local BLAST_HURRICANE_SFX = bn_assets.load_audio("tornado.ogg")

local EXPLOSION_TEXTURE = bn_assets.load_texture("bn4_spell_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("bn4_spell_explosion.animation")
local EXPLOSION_SFX = bn_assets.load_audio("explosion_defeatedmob.ogg")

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

		action.on_execute_func = function(self, user)
			local facing = user:facing()
			local function blast_expl(spawn_tile)
				local spell = Spell.new(user:team())
				spell:set_facing(facing)
				spell:set_texture(EXPLOSION_TEXTURE)
				spell:set_elevation(32)

				spell:set_hit_props(HitProps.new(
					20 * math.min(player:attack_level(), 5) + 60,
					Hit.Flinch | Hit.Flash,
					Element.Fire,
					player:context()
				))

				local spell_anim = spell:animation()
				spell_anim:load(EXPLOSION_ANIM_PATH)
				spell_anim:set_state("QUICK")
				spell_anim:on_complete(function()
					blast_expl(spell:get_tile(spell:facing(), 1))
					spell:delete()
				end)

				spell:set_tile_highlight(Highlight.Solid)
				spell.on_update_func = function(self)
					self:attack_tile()
				end

				spell.on_collision_func = function(self, other)
					local hit_fx = bn_assets.HitParticle.new("FIRE", math.random(-5, 5), -other:height() // 2)
					Field.spawn(hit_fx, other:current_tile())
					self:delete()
				end

				spell.on_delete_func = function(self)
					self:erase()
				end

				Resources.play_audio(EXPLOSION_SFX)
				Field.spawn(spell, spawn_tile)
			end
			self:on_anim_frame(7, function()
				blast_expl(player:get_tile(player:facing(), 1))
			end)
		end

		return action
	end

	player.calculate_card_charge_time_func = function(self, card_properties)
		if not card_properties.time_freeze and card_properties.element == Element.Fire and card_properties.can_boost then
			return 90
		end
	end


	player.charged_card_func = function()
		local action = Action.new(player, "BLAST_FIRE_COMPLETE")
		action:create_step()

		action.on_execute_func = function(self)
			local function attempt_fireball(tile, loops)
				if not tile then return end

				local fireball = Spell.new(player:team())
				fireball:set_facing(player:facing())
				fireball:set_hit_props(HitProps.new(
					30 * math.min(player:attack_level(), 5) + 70,
					Hit.Flinch | Hit.Flash,
					Element.Fire,
					player:context()
				))

				fireball:set_texture(ATTACKS_TEXTURE)

				fireball.can_move_to_func = function()
					return true
				end

				local spell_anim = fireball:animation()
				local move = false
				spell_anim:load(ATTACKS_ANIM_PATH)
				spell_anim:set_state("BLANK")
				spell_anim:set_playback(Playback.Loop)
				spell_anim:on_complete(function()
					loops = loops - 1
					if loops == 0 then
						Resources.play_audio(ATTACK_SFX)
						spell_anim:set_state("FLARE_BOMB_HORI")
						spell_anim:set_playback(Playback.Loop)
						move = true
					end
				end)

				fireball.on_update_func = function(self)
					if move then
						self:attack_tile()
						if not self:is_sliding() then
							local next_tile = self:get_tile(self:facing(), 1)

							if not next_tile then
								self:erase()
								return
							end

							self:slide(next_tile, 6)
						end
					end
				end

				fireball.on_collision_func = function(self, other)
					local other_sprite = other:sprite()
					local width = other_sprite:width()
					local height = other_sprite:height()

					local hit_effect = bn_assets.HitParticle.new("FIRE",
						(math.random(-50, 50) / 100) * width,
						(math.random(-50, 50) / 100) * height
					)

					fireball.can_move_to_func = function()
						return false
					end

					Field.spawn(hit_effect, self:current_tile())

					self:erase()
				end

				Field.spawn(fireball, tile)
			end

			local main = Field.find_tiles(function(tile)
				if not tile then return false end
				if tile:is_edge() then return false end
				if tile:y() ~= player:current_tile():y() then return false end
				if tile:get_tile(player:facing_away(), 1):is_edge() then return true end
				return false
			end)

			local tiles = Field.find_tiles(function(tile)
				if not tile then return false end
				if tile:is_edge() then return false end
				if tile:y() == player:current_tile():y() then return false end
				if tile:get_tile(player:facing_away(), 1):is_edge() then return true end
				return false
			end)

			attempt_fireball(main[1]:get_tile(player:facing_away(), 1), 1)

			for i = 1, #tiles, 1 do
				if #tiles > 0 then
					local rng = math.random(#tiles)
					attempt_fireball(tiles[rng]:get_tile(player:facing_away(), 1), i + 1)
					table.remove(tiles, rng)
				else
					return
				end
			end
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

		local action = Action.new(player, "BLAST_HURRICANE")
		action:set_lockout(ActionLockout.new_sequence())

		-- 10f startup
		local windup_step = action:create_step()
		local start_step = action:create_step()
		local wait_step = action:create_step()
		-- 10f post-attack endlag
		local lag_step = action:create_step()
		local finish_step = action:create_step()

		local active_spells = 0

		local function spawn_at(tile, show_visual)
			if not tile then return end

			local spell = Spell.new(player:team())
			spell:set_facing(player:facing())
			spell:set_tile_highlight(Highlight.Solid)

			if show_visual then
				spell:set_texture(ATTACKS_TEXTURE)

				local anim = spell:animation()
				anim:load(ATTACKS_ANIM_PATH)
				anim:set_state("TORNADO_MAIN")
				anim:set_playback(Playback.Loop)
			end

			spell:set_hit_props(HitProps.new(
				10 * math.min(player:attack_level(), 5) + 10,
				Hit.Flinch | Hit.Hit2,
				Element.Fire,
				Element.Wind,
				player:context()
			))

			local frames = 0
			local second_hit_done = false
			local third_hit_done = false
			spell.on_update_func = function(self)
				frames = frames + 1

				-- First hit immediately
				if frames == 1 then
					Resources.play_audio(BLAST_HURRICANE_SFX)
					self:attack_tile()
				end

				-- Second hit after 10f delay
				if frames >= 11 and not second_hit_done then
					self:attack_tile()
					second_hit_done = true
				end

				-- Third hit after 20f delay
				if frames >= 21 and not third_hit_done then
					self:attack_tile()
					third_hit_done = true
				end

				-- Delete attack after 40f
				if frames >= 40 then
					active_spells = math.max(0, active_spells - 1)
					self:erase()
				end
			end

			Field.spawn(spell, tile)
			active_spells = active_spells + 1
		end

		-- 10f windup
		local windup_frames = 0
		windup_step.on_update_func = function()
			windup_frames = windup_frames + 1
			if windup_frames >= 10 then
				windup_step:complete_step()
			end
		end

		start_step.on_update_func = function()
			start_step.on_update_func = nil

			local facing = player:facing()
			local front1 = player:get_tile(facing, 1)
			local front2 = player:get_tile(facing, 2)
			local front3 = player:get_tile(facing, 3)

			-- attack the panel in front
			spawn_at(front1, "DEFAULT", true)

			-- attack the panel 2 ahead
			spawn_at(front2, "DEFAULT", true)

			-- attack the panel 3 ahead
			spawn_at(front3, "DEFAULT", true)

			start_step:complete_step()
		end

		wait_step.on_update_func = function()
			if active_spells == 0 then
				wait_step:complete_step()
			end
		end

		-- 攻撃後の硬直 10f
		local lag_frames = 0
		lag_step.on_update_func = function()
			lag_frames = lag_frames + 1
			if lag_frames >= 10 then
				lag_step:complete_step()
			end
		end

		finish_step.on_update_func = function()
			finish_step:complete_step()
		end

		return action
	end
end
