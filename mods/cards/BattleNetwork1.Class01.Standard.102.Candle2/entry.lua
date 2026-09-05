---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = Resources.load_texture("candle.png")
local APPEAR_SFX = bn_assets.load_audio("appear.ogg")

-- customizable variables
local HEALTH = 50
local WAIT_TIMER = 12
local HEAL_INTERVAL = 12
local LIFETIME = 3000
-- total hp recovery: 250

---@param user Entity
local function create_candle(user)
	local team = user:team()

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

	candle:add_aux_prop(AuxProp.new()
		:declare_immunity(~0)
	)

	local animation = candle:animation()
	animation:load("candle.animation")
	animation:set_state("WAIT")
	animation:set_playback(Playback.Loop)

	candle.on_delete_func = function()
		candle:erase()
		Field.spawn(Explosion.new(), candle:current_tile())
	end

	-- handle update logic
	local time = 0
	local healtimer = 0
	local healing = false

	candle.on_update_func = function()
		if time == WAIT_TIMER then
			animation:set_state("IDLE")
			animation:set_playback(Playback.Loop)
			healing = true
		end

		if healing == true then
			if healtimer % HEAL_INTERVAL == 0 then
				Field.find_characters(function(e)
					if e:is_team(team) or e:id() == user:id() then
						e:set_health(e:health() + 1)
					end

					return false
				end)
			end

			healtimer = healtimer + 1
		end

		if time == LIFETIME then
			Field.spawn(Explosion.new(), candle:current_tile())
			candle:erase()
			return
		end

		time = time + 1
	end

	return candle
end

---@param user Entity
function card_init(user)
	local action = Action.new(user)

	action.on_execute_func = function()
		local tile = user:get_tile(user:facing(), 1)

		if tile and not tile:is_reserved() and tile:is_walkable() then
			Field.spawn(create_candle(user), tile)
			Resources.play_audio(APPEAR_SFX)
		end
	end

	return action
end