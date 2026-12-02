---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local ELEBALL_TEXTURE = Resources.load_texture("elesphere.png")
local ELEBALL_ANIM = _folder_path .. ("elesphere.animation")
local THUNDER_TEXTURE = Resources.load_texture("thunder.png")
local THUNDER_ANIM = _folder_path .. ("thunder.animation")
local APPEAR_TEXTURE = Resources.load_texture("appear.png")
local APPEAR_SFX = Resources.load_audio("appear.ogg")
local THUNDER_SFX = Resources.load_audio("plasma.ogg")

-- create appear artifact
local create_appear = function()
	local appear = Artifact.new()
	appear:set_texture("appear.png")
	appear:set_never_flip(true)

	local appear_animation = appear:animation()
	appear_animation:load("appear.animation")
	appear_animation:set_state("APPEAR")
	appear_animation:on_complete(function()
		appear:delete()
	end)

	return appear
end

---@param user Entity
local function create_eleball(user, props, tile)
	local team = user:team()

	-- customizable variables
	local HEALTH = 50
	local LIFETIME = 210
	local SWITCH_INTERVAL = 12

	local eleball = Obstacle.new(team)
	eleball:set_owner(user)
	eleball:set_texture(ELEBALL_TEXTURE)
	eleball:set_health(HEALTH)
	eleball:set_facing(user:facing())
	eleball:set_never_flip(false)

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
	eleball:add_defense_rule(break_defense)

	local animation = eleball:animation()
	animation:load(ELEBALL_ANIM)
	animation:set_state("IDLE")
	animation:set_playback(Playback.Loop)

	-- create thunder spell
	local create_thunder = function()
		local thunder = Spell.new(team)
		thunder:set_texture(THUNDER_TEXTURE)

		local thunder_animation = thunder:animation()
		thunder_animation:load(THUNDER_ANIM)
		thunder_animation:set_state("DEFAULT")
		thunder_animation:on_complete(function()
			thunder:erase()
		end)

		thunder:set_hit_props(
			HitProps.from_card(
				props,
				user:context(),
				Drag.None
			)
		)

		thunder.on_update_func = function(self)
			self:attack_tile()
		end

		thunder:set_tile_highlight(Highlight.Solid)
		Resources.play_audio(THUNDER_SFX, AudioBehavior.NoOverlap)

		return thunder
	end

	-- handle update logic
	local idletime = 0
	local attacktime = 0

	eleball.on_update_func = function(self)
		if idletime >= 28 then
			if attacktime == SWITCH_INTERVAL * 1 then
				Field.spawn(create_thunder(), tile:get_tile(Direction.Up, 1))
				Field.spawn(create_thunder(), tile:get_tile(Direction.Down, 1))
			end

			if attacktime == SWITCH_INTERVAL * 2 then
				Field.spawn(create_thunder(), tile:get_tile(Direction.join(user:facing_away(), Direction.Up), 1))
				Field.spawn(create_thunder(), tile:get_tile(Direction.join(user:facing(), Direction.Down), 1))
			end

			if attacktime == SWITCH_INTERVAL * 3 then
				Field.spawn(create_thunder(), tile:get_tile(Direction.Left, 1))
				Field.spawn(create_thunder(), tile:get_tile(Direction.Right, 1))
			end

			if attacktime == SWITCH_INTERVAL * 4 then
				Field.spawn(create_thunder(), tile:get_tile(Direction.join(user:facing(), Direction.Up), 1))
				Field.spawn(create_thunder(), tile:get_tile(Direction.join(user:facing_away(), Direction.Down), 1))

				attacktime = 0
			end

			attacktime = attacktime + 1
		end

		if idletime == LIFETIME then
			Field.spawn(create_appear(), tile)
			eleball:delete()
			return
		end

		idletime = idletime + 1
	end

	eleball.on_delete_func = function()
		eleball:erase()
	end

	Field.spawn(eleball, tile)
end

---@param user Entity
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_SHOOT")

	action:override_animation_frames(
		{
			{ 1, 1 },
			{ 2, 2 },
			{ 3, 1 },
			{ 4, 16 }
		}
	)

	action:set_lockout(ActionLockout.new_animation())

	action.on_execute_func = function(self, user)

		-- buster attachment
		local buster = self:create_attachment("BUSTER")
		local buster_sprite = buster:sprite()
		buster_sprite:set_texture(user:texture())
		buster_sprite:set_layer(-2)
		buster_sprite:use_root_shader(true)
		buster_sprite:set_palette(user:palette())

		local buster_anim = buster:animation()
		buster_anim:copy_from(user:animation())
		buster_anim:set_state("BUSTER")

		self:on_anim_frame(2, function()
			local tile = user:get_tile(user:facing(), 1)

			if tile and not tile:is_reserved() and tile:is_walkable() then
				create_eleball(user, props, tile)
				Resources.play_audio(APPEAR_SFX)
				Field.spawn(create_appear(), tile)
			end
		end)
	end

	return action
end
