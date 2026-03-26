function card_init(user, props)
	local state = "CHARACTER_IDLE"

	local user_anim = user:animation()

	-- In case an entity without a standard-named state uses it, use the current state of the entity.
	if not user:animation():has_state(state) then state = user:animation():state() end

	-- This chip mod was made with BN4 Mega Man in mind. Be sure to use the proper animation state for him.
	if user_anim:has_state("JUNK_POLTERGEIST") then state = "JUNK_POLTERGEIST" end

	local action = Action.new(user, state)

	local frame_delay = {}

	for i = 1, 10, 1 do
		table.insert(frame_delay, i, { 1, 60 })
	end

	action:override_animation_frames(frame_delay)
	action:set_lockout(ActionLockout.new_animation())

	local obstacle_list;

	local timer = 0

	action.on_execute_func = function(self, user)
		obstacle_list = Field.find_obstacles(function(obstacle)
			return obstacle:hittable() and obstacle:owner() ~= nil
		end)
	end

	---@param entity Entity
	local function throw_obstacle(entity)
		local spell = Spell.new(user:team())
		spell:set_hit_props(
			HitProps.from_card(
				props,
				user:context(),
				Drag.None
			)
		)

		spell:set_texture(entity:texture())
		spell:animation():copy_from(entity:animation())
		spell:animation():set_state(entity:animation():state())
		spell:set_facing(entity:facing())
		spell:set_elevation(entity:elevation())
		spell:set_height(entity:height())

		local shake_wait = 40

		spell.on_update_func = function()
			if spell:elevation() < spell:height() then
				spell:set_elevation(spell:elevation() + 4)
				return
			end

			if shake_wait > 0 then
				shake_wait = shake_wait - 1
				spell:set_movement_offset(math.random(-1, 1), math.random(-1, 1))
				return
			end

			local list = Field.find_nearest_characters(spell, function(ent)
				if Living.from(ent) == nil then return false end
				if ent:is_team(user:team()) then return false end
				return ent:hittable()
			end)

			if #list < 1 then
				return spell:delete()
			end

			local target_tile = list[1]:current_tile()

			local elevation_change = math.max(0, spell:elevation() / 6)

			spell:slide(target_tile, 6)

			spell.on_update_func = function()
				spell:set_elevation(math.floor(spell:elevation() - elevation_change))

				if not spell:is_moving() then
					spell:attack_tile()
					spell:erase()
				end
			end
		end

		spell.on_spawn_func = function()
			entity:erase()
		end

		Field.spawn(spell, entity:current_tile())
	end

	local end_wait_delay = 3

	action.on_update_func = function(self)
		timer = timer + 1

		if timer % 20 ~= 0 then return end

		if #obstacle_list == 0 then
			end_wait_delay = end_wait_delay - 1

			if end_wait_delay <= 0 then
				self:end_action()
			end

			return
		end

		local obstacle = table.remove(obstacle_list, 1)

		obstacle:cancel_actions()

		throw_obstacle(obstacle)
	end

	return action
end
