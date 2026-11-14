---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local ROOK_TEXTURE = bn_assets.load_texture("rook.png")
local ROOK_ANIM = bn_assets.fetch_animation_path("rook.animation")

local SPAWN_SFX = bn_assets.load_audio("obstacle_spawn.ogg")
local GUARD_SFX = bn_assets.load_audio("guard.ogg")

---@param user Entity
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_IDLE")
	action:set_lockout(ActionLockout.new_sequence())

	action.on_execute_func = function()
		local target_tile = user:get_tile(user:facing(), 1)


		if not target_tile or target_tile:is_reserved() or not target_tile:is_walkable() then
			return
		end

		local time = 0
		local expire = 2400
		local broken = false

		local rook = Obstacle.new(user:team())
		rook:set_facing(user:facing())

		rook:set_texture(ROOK_TEXTURE)
		--rook:load_animation(ROOK_ANIM)
		rook:set_health(400)
		rook:enable_hitbox(true)

		local rook_animation = rook:animation()
		rook_animation:load(ROOK_ANIM)
		rook_animation:set_state("DEFAULT")

		-- immune to statuses
  		rook:add_aux_prop(AuxProp.new():declare_immunity(~Hit.None))

		-- change to break state when hit with a Break hit
		local break_defense = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
		break_defense.defense_func = function(defense, _, defender, hit_props)
			defense:block_damage()
			
			local break_hit = hit_props.element == Element.Break
				or hit_props.secondary_element == Element.Break
				or hit_props.flags & Hit.PierceGuard ~= 0

			if break_hit and not defense:damage_blocked() then
				rook_animation:set_state("DESTROYED")
				rook_animation:on_complete(function()
					rook:delete()
				end)
				broken = true
			end
			Resources.play_audio(GUARD_SFX, AudioBehavior.NoOverlap)
		end
		rook:add_defense_rule(break_defense)

		
		rook.on_update_func = function(self, other)
			
			time = time + 1

			if time == expire then
				rook_animation:set_state("APPEAR")
				rook_animation:on_complete(function()
					rook:delete()
				end)
			end
		end

		rook.on_delete_func = function(self)
			rook:erase()
		end

		Resources.play_audio(SPAWN_SFX)
		Field.spawn(rook, target_tile)
	end

	return action
end