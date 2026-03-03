local bn_assets = require("BattleNetwork.Assets")

---@type SwordLib
local SwordLib = require("dev.konstinople.library.sword")

local sword = SwordLib.new_sword()
sword:set_default_blade_texture(bn_assets.load_texture("sword_blades.png"))
sword:set_default_blade_animation_path(bn_assets.fetch_animation_path("sword_blades.animation"))

local SLASH_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")

local AUDIO = bn_assets.load_audio("sword.ogg")
local DREAM_AUDIO = bn_assets.load_audio("lifesword.ogg")

local SUCCESS_AUDIO = bn_assets.load_audio("confirm_chime.ogg")

local recipes = {
	{
		name = "long",
		pattern = {
			{ "down" },
			{ "down", "right" },
			{ "right" }
		}
	},
	{
		name = "wide",
		pattern = {
			{ "up" },
			{ "right" },
			{ "down" }
		}
	},
	{
		name = "fighter",
		pattern = {
			{ "left" },
			{ "down", "left" },
			{ "down" },
			{ "down", "right" },
			{ "right" }
		}
	},
	{
		name = "sonic",
		pattern = {
			{ "left" },
			{ "b" },
			{ "right" },
			{ "b" }
		}
	},
	{
		name = "dream",
		pattern = {
			{ "down" },
			{ "left" },
			{ "up" },
			{ "right" },
			{ "down" }
		}
	},
	{
		name = "elemental sonic",
		pattern = {
			{ "b" },
			{ "b" },
			{ "left" },
			{ "down" },
			{ "up" }
		}
	}
}

local function deep_clone(t)
	if type(t) ~= "table" then
		return t
	end

	local o = {}
	for k, v in pairs(t) do
		o[k] = deep_clone(v)
	end
	return o
end

local function contains(t, value)
	for k, v in ipairs(t) do
		if v == value then
			return true
		end
	end
	return false
end

local function get_first_completed_recipe(matching)
	for _, recipe in ipairs(matching) do
		if recipe.current_step > #recipe.pattern then
			Resources.play_audio(SUCCESS_AUDIO)
			return recipe.name
		end
	end

	return nil
end

---@param user Entity
---@param props CardProperties
---@param state string
---@param offset_list {x: number, y: number}[]
---@param slides? boolean
---@param pierces? boolean
local function spawn_attack(user, props, state, offset_list, slides, pierces)
	local spawn_tile = user:get_tile(user:facing(), 1)

	if not spawn_tile then return end

	local slash = Spell.new(user:team())
	slash:set_facing(user:facing())
	slash:set_texture(SLASH_TEXTURE)

	if state == "SONIC_FIRE" then props.secondary_element = Element.Fire end
	if state == "SONIC_AQUA" then props.secondary_element = Element.Aqua end
	if state == "SONIC_ELEC" then props.secondary_element = Element.Elec end
	if state == "SONIC_WOOD" then props.secondary_element = Element.Wood end

	local anim = slash:animation()

	anim:load(SLASH_ANIM_PATH)
	anim:set_state(state)

	if slides then
		anim:set_playback(Playback.Loop)
	else
		anim:on_complete(function()
			slash:delete()
		end)
	end

	slash.can_move_to_func = function()
		return pierces == true or slides == true
	end

	local hit_props =
			HitProps.from_card(
				props,
				user:context(),
				Drag.None
			)

	local attack_spell = Spell.new(user:team())
	attack_spell:set_hit_props(hit_props)

	attack_spell.on_collision_func = function(self, other)
		if not pierces then
			slides = false
		end
		if slides and not pierces then slash:delete() end
	end

	---@type Entity?
	local cross_hitbox

	if state == "CROSS" then
		hit_props.flags = hit_props.flags & ~Hit.Flash

		cross_hitbox = Spell.new()
		cross_hitbox:set_hit_props(hit_props)
		Field.spawn(cross_hitbox, spawn_tile)
	end

	local slid = false
	slash.on_update_func = function(self)
		local own_tile = self:current_tile()

		if not attack_spell:deleted() then
			if cross_hitbox then
				cross_hitbox:attack_tile(own_tile)
			end

			attack_spell:attack_tile(own_tile)

			for index, value in ipairs(offset_list) do
				local attack_tile = own_tile:get_tile(self:facing(), value.x)
				attack_tile = attack_tile and attack_tile:get_tile(Direction.Down, value.y)

				if attack_tile ~= nil then
					attack_spell:attack_tile(attack_tile)
				end
			end

			if not slides then
				attack_spell:delete()
			end
		end

		if own_tile:is_edge() then return self:delete() end

		if slides and not self:is_moving() then
			self:slide(own_tile:get_tile(self:facing(), 1), 4, function()
				slid = true
			end)
		elseif not slides and not self:is_moving() and slid then
			self:delete()
		end
	end

	slash.on_delete_func = function(self)
		self:erase()
		attack_spell:delete()

		if cross_hitbox then
			cross_hitbox:delete()
		end
	end

	Field.spawn(slash, spawn_tile)
	Field.spawn(attack_spell, user:current_tile())
end

function card_init(actor, props)
	local matching = deep_clone(recipes)

	for _, recipe in ipairs(matching) do
		recipe.current_step = 1
	end

	local action = Action.new(actor, "IDLE")
	action:set_lockout(ActionLockout.new_sequence())

	local remaining_time = 46 -- frame timer
	local held_use = false

	local step1 = action:create_step()
	step1.on_update_func = function()
		remaining_time = remaining_time - 1

		local holding_use = actor:input_has(Input.Pressed.Use) or actor:input_has(Input.Held.Use)
		held_use = held_use or holding_use

		if remaining_time < 0 or (held_use and not holding_use) or get_first_completed_recipe(matching) ~= nil then
			step1:complete_step()
			return
		end

		local drop_list = {}
		local inputs = {
			up = actor:input_has(Input.Pressed.Up),
			down = actor:input_has(Input.Pressed.Down),
			left = actor:input_has(Input.Pressed.Left),
			right = actor:input_has(Input.Pressed.Right),
			b = actor:input_has(Input.Pressed.Shoot)
		}

		local function inputs_fail(required_inputs)
			-- has an input that should not be held
			for name, held in pairs(inputs) do
				if held and not contains(required_inputs, name) then
					return true
				end
			end
			return false
		end

		local function inputs_match(required_inputs)
			for _, name in ipairs(required_inputs) do
				if not inputs[name] then
					return false
				end
			end

			return true
		end

		for i, recipe in ipairs(matching) do
			local last_required_inputs = recipe.pattern[recipe.current_step - 1]
			local required_inputs = recipe.pattern[math.min(recipe.current_step, #recipe.pattern)]
			local fails_current_requirements = inputs_fail(required_inputs)

			if fails_current_requirements and (not last_required_inputs or inputs_fail(last_required_inputs)) then
				-- has an input that failed to match the current + previous requirements
				drop_list[#drop_list + 1] = i
			elseif not fails_current_requirements and recipe.current_step <= #recipe.pattern and inputs_match(required_inputs) then
				-- has all of the required inputs to continue
				recipe.current_step = recipe.current_step + 1
			end
		end

		for i, v in ipairs(drop_list) do
			table.remove(matching, v - i + 1)
		end
	end

	local step2 = action:create_step()
	step2.on_update_func = function()
		local attack_name = get_first_completed_recipe(matching)

		if attack_name == "wide" then
			actor:queue_action(sword:create_action(actor, function()
				spawn_attack(actor, props, "WIDE",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					}
				)

				Resources.play_audio(AUDIO)
			end))
		elseif attack_name == "sonic" then
			actor:queue_action(sword:create_action(actor, function()
				spawn_attack(actor, props, "SONIC",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))

			actor:queue_action(sword:create_action(actor, function()
				spawn_attack(actor, props, "SONIC",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))

			actor:queue_action(sword:create_action(actor, function()
				spawn_attack(actor, props, "SONIC",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))
		elseif attack_name == "long" then
			actor:queue_action(sword:create_action(actor, function()
				spawn_attack(actor, props, "LONG",
					{
						{ x = 1, y = 0 }
					}
				)

				Resources.play_audio(AUDIO)
			end))
		elseif attack_name == "dream" then
			actor:queue_action(sword:create_action(actor, function()
				spawn_attack(actor, props, "DREAM",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 },
						{ x = 1, y = -1 },
						{ x = 1, y = 0 },
						{ x = 1, y = 1 },
					}
				)

				Resources.play_audio(DREAM_AUDIO)
			end))
		elseif attack_name == "fighter" then
			actor:queue_action(sword:create_action(actor, function()
				spawn_attack(actor, props, "BIG", {
					{ x = 1, y = 0 },
					{ x = 2, y = 0 }
				})

				Resources.play_audio(AUDIO)
			end))
		elseif attack_name == "elemental sonic" then
			actor:queue_action(sword:create_action(actor, function()
				props.hit_flags = props.hit_flags & ~Hit.Flash
				spawn_attack(actor, props, "SONIC_FIRE",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))

			actor:queue_action(sword:create_action(actor, function()
				spawn_attack(actor, props, "SONIC_AQUA",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))

			actor:queue_action(sword:create_action(actor, function()
				spawn_attack(actor, props, "SONIC_ELEC",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))

			actor:queue_action(sword:create_action(actor, function()
				props.hit_flags = props.hit_flags | Hit.Flash
				spawn_attack(actor, props, "SONIC_WOOD",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))
		else
			actor:queue_action(sword:create_action(actor, function()
				spawn_attack(actor, props, "DEFAULT", {})

				Resources.play_audio(AUDIO)
			end))
		end

		step2:complete_step()
	end


	return action
end
