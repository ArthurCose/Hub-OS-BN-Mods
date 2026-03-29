local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = bn_assets.load_texture("fire_hit.png")
local ANIM_PATH = bn_assets.fetch_animation_path("fire_hit.animation")
local AUDIO = bn_assets.load_audio("firehit1.ogg")

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user)

	local function spawn_spells()
		local facing_multiplier = 1

		if user:facing() == Direction.Left then
			facing_multiplier = -1
		end

		local nearest_x = Field.width()
		local nearest_enemies = {}

		local user_x = user:current_tile():x()

		Field.find_characters(function(character)
			if character:is_team(user:team()) or not character:hittable() then
				return false
			end

			local x_dist = character:current_tile():x() - user_x
			x_dist = x_dist * facing_multiplier

			if x_dist > nearest_x or x_dist < 1 then
				-- behind or not on the nearest column
				return false
			end

			if x_dist < nearest_x then
				-- update nearest_x and forget about the other enemies
				nearest_x = x_dist
				nearest_enemies = {}
			end

			nearest_enemies[#nearest_enemies + 1] = character

			return false
		end)

		for _, enemy in ipairs(nearest_enemies) do
			local enemy_tile = enemy:current_tile()

			-- resolve x_dist and restrict to 3 tiles away
			local x_dist = math.abs(enemy_tile:x() - user_x)
			x_dist = math.min(x_dist, 3)

			local spawn_tile = Field.tile_at(user_x + x_dist * facing_multiplier, enemy_tile:y())

			if spawn_tile then
				local spell = Spell.new(user:team())
				spell:set_facing(user:facing())
				spell:set_hit_props(HitProps.from_card(props, user:context()))

				spell.on_spawn_func = function()
					Resources.play_audio(AUDIO)
				end

				local timer = 0
				spell.on_update_func = function()
					if timer < 15 then
						-- warning
						spell:current_tile():set_highlight(Highlight.Flash)
						timer = timer + 1
						return
					end

					-- add visual
					spell:set_texture(TEXTURE)

					local spell_anim = spell:animation()
					spell_anim:load(ANIM_PATH)
					spell_anim:set_state("DEFAULT")
					spell_anim:on_complete(function()
						spell:erase()
					end)

					-- change update function
					spell.on_update_func = function()
						spell:attack_tile()
					end
				end

				spell.on_attack_func = function(_, other)
					local particle = bn_assets.HitParticle.new("FIRE")
					particle:set_layer(-2)
					particle:set_offset(
						math.random(-16, 16),
						math.random(-12, 12) - other:height() // 2
					)
					Field.spawn(particle, other:current_tile())
				end

				Field.spawn(spell, spawn_tile)
			end
		end
	end

	action:set_lockout(ActionLockout.new_async(20))

	action.on_execute_func = function(self)
		spawn_spells()
	end

	return action
end
