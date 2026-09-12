---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = Resources.load_texture("candle.png")
local APPEAR_SFX = bn_assets.load_audio("appear.ogg")
local TRANSPARENT = Color.new(0, 0, 0, 0)

---@param user Entity
local function create_candle(user, tile)
	local team = user:team()

	-- customizable variables
	local HEALTH = 50
	local HEAL_INTERVAL = 3
	local MAX_HEALING = 400
	local FLICKER_DURATION = 15
	local LIFETIME = 1200

	local candle = Obstacle.new(team)
	candle:set_owner(user)
	candle:set_texture(TEXTURE)
	candle:set_health(HEALTH)
	candle:set_never_flip(true)
	candle:set_frozen(TurnGauge.frozen())

	-- instantly delete when hit with a Break hit
	local break_defense = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
	break_defense.defense_func = function(defense, _, defender, hit_props)
		local break_hit = hit_props.element == Element.Break
			or hit_props.secondary_element == Element.Break
			or hit_props.flags & Hit.PierceGuard ~= 0

		if break_hit and not defense:damage_blocked() then
			defender:delete()
		end
	end
	candle:add_defense_rule(break_defense)

	local animation = candle:animation()
	animation:load("candle.animation")
	animation:set_state("WAIT")
	animation:set_playback(Playback.Loop)

	-- handle update logic
	local time = 0
	local healtimer = 0
	local heal_times = 0
	local tracked_auxprops = {}

	candle.on_update_func = function(self)
		if heal_times < MAX_HEALING then
			if healtimer % HEAL_INTERVAL == 0 then
				heal_times = heal_times + 1
				Field.find_characters(function(tem)
					if team ~= Team.Other then
						if tem:team() == team then
							tem:set_health(tem:health() + 1)
							if tracked_auxprops[tem:id()] then
								return
							end
							local atk_prop = AuxProp.new()
								:require_card_damage(Compare.GE, 1)
								:increase_card_damage("10")
							tem:add_aux_prop(atk_prop)

							tracked_auxprops[tem:id()] = { atk_prop }
						end
					else
						if not user then return end
						user:set_health(user:health() + 1)
						if tracked_auxprops[tem:id()] then
							return
						end
						local atk_prop = AuxProp.new()
							:require_card_damage(Compare.GE, 1)
							:increase_card_damage("10")
						tem:add_aux_prop(atk_prop)

						tracked_auxprops[tem:id()] = { atk_prop }
					end
					return false
				end)
			end
		end

		healtimer = healtimer + 1
		time = time + 1

		if time == LIFETIME then
			candle:delete()
			return
		end

		if time == FLICKER_DURATION then
			animation:set_state("IDLE")
			animation:set_playback(Playback.Loop)
		elseif time > FLICKER_DURATION then
			return
		end

		-- flickering logic
		if time % 2 == 0 then
			candle:set_color(TRANSPARENT)
		end
	end

	candle.on_delete_func = function()
		Field.find_characters(function(tem)
			local aux_props = tracked_auxprops[tem:id()]
			if not aux_props then
				return
			end
			if team ~= Team.Other then
				if tem:team() == team then
					for _, aux_prop in ipairs(aux_props) do
						tem:remove_aux_prop(aux_prop)
					end

					tracked_auxprops[tem:id()] = nil
				end
			else
				if not user then return end
				for _, aux_prop in ipairs(aux_props) do
					tem:remove_aux_prop(aux_prop)
				end

				tracked_auxprops[tem:id()] = nil
			end
			return false
		end)
		candle:erase()
		Field.spawn(Explosion.new(), candle:current_tile())
	end

	Field.spawn(candle, tile)
end

---@param user Entity
function card_init(user)
	local action = Action.new(user)

	action.on_execute_func = function()
		local tile = user:get_tile(user:facing(), 1)

		if tile and not tile:is_reserved() and tile:is_walkable() then
			create_candle(user, tile)
			Resources.play_audio(APPEAR_SFX)
		end
	end

	return action
end
