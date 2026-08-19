---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local ANUBIS_TEXTURE = bn_assets.load_texture("anubis.png")
local ANUBIS_ANIM_PATH = bn_assets.fetch_animation_path("anubis.animation")

local LANDING_AUDIO = bn_assets.load_audio("gaia_hammer.ogg")

local DRAIN_RATE = 6
local DRAIN_HIT_PROPS = HitProps.new(
	1,
	Hit.Drain | Hit.NoCounter | Hit.PierceInvis | Hit.RetainIntangible,
	Element.None
)

function card_init(user, props)
	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())

	action.on_execute_func = function()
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
		local hit_props = HitProps.from_card(
			props,
			user:context()
		)

		anubis:set_hit_props(hit_props)

		anubis.on_collision_func = function(self, other)
			other:apply_status(Hit.PoisonLDR, 1210)
			anubis:delete()
		end

		-- Can't move it, too heavy.
		anubis.can_move_to_func = function() return false end

		local shake = true
		local poison_components = {}

		local timer = 3000
		local smoke_spawned = false
		local team = user:team()

		anubis.on_update_func = function()
			timer = timer - 1
			if timer <= 0 then
				anubis:delete()
				return
			end

			if anubis:elevation() > 0 then
				anubis:set_elevation(anubis:elevation() - 8)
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

			Field.find_characters(function(entity)
				local id = entity:id()

				if not entity:is_team(team) and not poison_components[id] then
					local component = entity:create_component(Lifetime.ActiveBattle)

					local time = 0
					component.on_update_func = function()
						if anubis:deleted() then
							component:eject()
							return
						end

						local tile_team = entity:current_tile():team()
						if tile_team == team and tile_team ~= Team.Other then
							-- not on a panel we're affecting
							time = 0
							return
						end

						if time % DRAIN_RATE == 0 then
							entity:hit(DRAIN_HIT_PROPS)
						end

						time = time + 1
					end

					poison_components[id] = component
				end

				return false
			end)

			if smoke_spawned == false then
				local smoke = bn_assets.ParticlePoof.new("BIG_PURPLE")

				smoke:on_erase(function()
					smoke_spawned = false
				end)

				local enemy_tiles = Field.find_tiles(function(tile)
					return (tile:team() ~= team or tile:team() == Team.Other) and
							not tile:is_edge() and
							tile ~= anubis:current_tile()
				end)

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

		anubis.on_delete_func = function()
			local explosion = Explosion.new()
			explosion:set_layer(-2)
			Field.spawn(explosion, anubis:current_tile())

			anubis:erase()
		end

		Field.spawn(anubis, spawn_tile)
	end

	return action
end
