local bn_assets = require("BattleNetwork.Assets")

local ANUBIS_TEXTURE = bn_assets.load_texture("anubis.png")
local ANUBIS_ANIM_PATH = bn_assets.fetch_animation_path("anubis.animation")

local SMOKE_TEXTURE = bn_assets.load_texture("poof.png")
local SMOKE_ANIM_PATH = bn_assets.fetch_animation_path("poof.animation")

local LANDING_AUDIO = bn_assets.load_audio("gaia_hammer.ogg")

local DRAIN_RATE = 6

function card_init(actor, props)
	local action = Action.new(actor)
	action:set_lockout(ActionLockout.new_sequence())

	action.on_execute_func = function(self, user)
		local spawn_tile = user:get_tile(user:facing(), 1)

		if not spawn_tile then
			action:end_action()
			return
		end

		local anubis = Obstacle.new(Team.Other)
		anubis:set_facing(user:facing())
		anubis:set_texture(ANUBIS_TEXTURE)
		anubis:set_height(45)
		anubis:sprite():set_layer(-1)

		local anim = anubis:animation()
		anim:load(ANUBIS_ANIM_PATH)
		anim:set_state("DEFAULT")
		anim:set_playback(Playback.Loop)

		anubis:set_health(100)
		anubis:set_elevation(104)

		local anubis_aux = AuxProp:new():declare_immunity(~0)
		anubis:add_aux_prop(anubis_aux)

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
		anubis:add_defense_rule(break_defense)

		local step = action:create_step()
		step.on_update_func = function()
			if anubis:elevation() > 0 then return end

			anubis:set_owner(user)

			step:complete_step()
		end

		-- define anubis collision hitprops
		local hit_props = HitProps.new(
			props.damage,
			props.hit_flags,
			props.element,
			props.secondary_element,
			user:context(),
			Drag.None
		)

		anubis:set_hit_props(hit_props)

		anubis.on_collision_func = function(self, other)
			other:apply_status(Hit.PoisonLDR, 1210)
			anubis:delete()
		end

		-- Can't move it, too heavy.
		anubis.can_move_to_func = function() return false end

		local shake = true
		local auxprop_array = {}
		local enemy_poisoned = {}

		local enemies = Field.find_characters(function(entity)
			if entity:team() ~= user:team() or entity:team() == Team.Other then
				auxprop_array[#auxprop_array + 1] = AuxProp.new()
					:drain_health(1)
					:require_interval(DRAIN_RATE)
				enemy_poisoned[#enemy_poisoned + 1] = false
				return true
			end
			return false
		end)

		local timer = 3000
		local smoke_spawned = false
		local team = user:team()

		anubis.on_update_func = function(self)
			timer = timer - 1
			if timer <= 0 then
				anubis:delete()
				return
			end

			if self:elevation() > 0 then
				self:set_elevation(self:elevation() - 8)
				return
			end

			local current_tile = anubis:current_tile()
			if not current_tile then
				anubis:delete()
				return
			end
			if not current_tile:is_walkable() then
				anubis:delete()
				return
			end
			if current_tile:state() == TileState.Broken then
				anubis:delete()
				return
			end
			current_tile:attack_entities(anubis)

			local poisoned_tiles = {}

			for i = 0, Field.width() - 1, 1 do
				for j = 0, Field.height() - 1, 1 do
					local tile = Field.tile_at(i, j)

					if tile and (tile:team() ~= team or tile:team() == Team.Other) and not tile:is_edge() then
						poisoned_tiles[#poisoned_tiles + 1] = tile
					end
				end
			end

			Field.find_characters(function(entity)
				if not entity:is_team(team) then
					for _, enemy in ipairs(enemies) do
						if entity:id() == enemy:id() then
							return false
						end
					end
					auxprop_array[#auxprop_array + 1] = AuxProp.new()
						:drain_health(1)
						:require_interval(DRAIN_RATE)
					enemy_poisoned[#enemy_poisoned + 1] = false
					enemies[#enemies + 1] = entity
				end

				return false
			end)

			for i = #enemies, 1, -1 do
				local enemy = enemies[i]

				if enemy:deleted() then
					table.remove(enemies, i)
					table.remove(auxprop_array, i)
					table.remove(enemy_poisoned, i)
					goto continue
				end

				local tile_team = enemy:current_tile():team()
				local enemy_tile_is_enemy_team = tile_team ~= team or tile_team == Team.Other

				if enemy_tile_is_enemy_team and not enemy_poisoned[i] then
					enemy:add_aux_prop(auxprop_array[i])
					enemy_poisoned[i] = true
				elseif enemy_poisoned[i] and not enemy_tile_is_enemy_team then
					enemy_poisoned[i] = false
					enemy:remove_aux_prop(auxprop_array[i])
				end

				::continue::
			end

			if smoke_spawned == false then
				local smoke = Poof.new()
				local smoke_sprite = smoke:sprite()
				local smoke_animation = smoke:animation()
				smoke_sprite:set_texture(SMOKE_TEXTURE)
				smoke_animation:load(SMOKE_ANIM_PATH)
				smoke_animation:set_state("BIG_PURPLE")
				smoke_animation:set_playback(Playback.Once)

				smoke_animation:on_complete(function()
					smoke:erase()
					smoke_spawned = false
				end)

				local enemy_tiles = {}

				for x = 0, Field.width() - 1, 1 do
					for y = 0, Field.height() - 1, 1 do
						local tile = Field.tile_at(x, y)

						if
							tile and
							(tile:team() ~= team or tile:team() == Team.Other) and
							not tile:is_edge() and
							tile ~= self:current_tile()
						then
							enemy_tiles[#enemy_tiles + 1] = tile
						end
					end
				end

				if #enemy_tiles > 0 then
					local random_index = math.random(1, #enemy_tiles)
					Field.spawn(smoke, enemy_tiles[random_index])
					smoke_spawned = true
				end
			end

			if shake then
				Field.shake(8, 30)
				Resources.play_audio(LANDING_AUDIO)

				shake = false
			end
		end

		anubis:on_erase(function()
			local non_hole_delete = true

			for _, poison in ipairs(enemy_poisoned) do
				if not poison then
					non_hole_delete = false
					break
				end
			end

			if non_hole_delete then
				for i, enemy in ipairs(enemies) do
					if not enemy:deleted() then
						enemy:remove_aux_prop(auxprop_array[i])
					end
				end
			end
		end)

		anubis.on_delete_func = function(self)
			local fx = Explosion.new()

			local fx_anim = fx:animation()

			fx_anim:on_complete(function()
				fx:erase()
			end)

			fx:sprite():set_layer(-2)
			Field.spawn(fx, self:current_tile())

			anubis:erase()
		end

		Field.spawn(anubis, spawn_tile)
	end

	return action
end
