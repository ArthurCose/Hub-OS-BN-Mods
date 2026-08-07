---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local PAWN_TEXTURE = Resources.load_texture("pawn.png")
local PAWN_ANIM = "pawn.animation"

local SLASH_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")

local SLASH_SFX = bn_assets.load_audio("sword.ogg")
local SPAWN_SFX = bn_assets.load_audio("obstacle_spawn.ogg")
local CONFIRM_SFX = bn_assets.load_audio("confirm_chime.ogg")

---@param user Entity
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_IDLE")
	action:set_lockout(ActionLockout.new_sequence())

	action.on_execute_func = function()
		local target_tile = user:get_tile(user:facing(), 1)

		if user:input_has(Input.Held.Left) then
     		if user:facing() == Direction.Right then
				target_tile = user:get_tile(Direction.Left, 1)
			else
				target_tile = user:get_tile(Direction.Right, 1)
			end
			Resources.play_audio(CONFIRM_SFX)
		elseif user:input_has(Input.Held.Right) then
			if user:facing() == Direction.Right then
				target_tile = user:get_tile(Direction.Right, 1)
			else
				target_tile = user:get_tile(Direction.Left, 1)
			end
			Resources.play_audio(CONFIRM_SFX)
		elseif user:input_has(Input.Held.Up) then
			target_tile = user:get_tile(Direction.Up, 1)
			Resources.play_audio(CONFIRM_SFX)
		elseif user:input_has(Input.Held.Down) then
			target_tile = user:get_tile(Direction.Down, 1)
			Resources.play_audio(CONFIRM_SFX)
		end

		if not target_tile or target_tile:is_reserved() or not target_tile:is_walkable() then
			return
		end

		local time = 0
		local expire = 1536
		local cooldown = 0
		local heat = 75
		local broken = false

		local pawn = Obstacle.new(user:team())
		pawn:set_facing(user:facing())

		pawn:set_texture(PAWN_TEXTURE)
		--pawn:load_animation(PAWN_ANIM)
		pawn:set_health(400)
		pawn:enable_hitbox(true)

		local pawn_animation = pawn:animation()
		pawn_animation:load(PAWN_ANIM)
		pawn_animation:set_state("APPEAR")
		pawn_animation:on_complete(function()
			pawn_animation:set_state("DEFAULT")
			pawn_animation:set_playback(Playback.Loop)
		end)

		-- immune to statuses
  		pawn:add_aux_prop(AuxProp.new():declare_immunity(~Hit.None))

		-- change to break state when hit with a Break hit
		local break_defense = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
		break_defense.defense_func = function(defense, _, defender, hit_props)
			local break_hit = hit_props.element == Element.Break
				or hit_props.secondary_element == Element.Break
				or hit_props.flags & Hit.PierceGuard ~= 0

			if break_hit and not defense:damage_blocked() then
				pawn_animation:set_state("DESTROYED")
				pawn_animation:on_complete(function()
					pawn_animation:set_state("APPEAR")
					pawn_animation:on_complete(function()
						pawn:delete()
					end)
				end)
				broken = true
			end
		end
		pawn:add_defense_rule(break_defense)

		local function spawn_cut(user, props, spawn_tile)
			if not spawn_tile then return end
			
			local cut = Spell.new(user:team())
			cut:set_facing(user:facing())
			local hit_props = HitProps.from_card(props, user:context(), Drag.None)
			hit_props.element = Element.Sword
			cut:set_hit_props(hit_props)
			cut:set_texture(SLASH_TEXTURE)
			
			local cut_anim = cut:animation()
			cut_anim:load(SLASH_ANIM_PATH)
			cut_anim:set_state("LONG")
			
			cut_anim:on_complete(function()
				cut:delete()
			end)

			-- attack on the first frame
			cut.on_spawn_func = function()
				cut:attack_tile()
				cut:attack_tile(cut:get_tile(cut:facing(), 1))
				Resources.play_audio(SLASH_SFX)
			end
					
			-- spawn the cut
			Field.spawn(cut, spawn_tile)
		end

		
		if props.hit_flags & Hit.ailments() ~= 0 then heat = 150 end
		pawn.on_update_func = function(self, other)
			
			time = time + 1

			if cooldown > 0 then cooldown = cooldown - 1 end

			if time == expire then
				pawn_animation:set_state("APPEAR")
				pawn_animation:on_complete(function()
					pawn:delete()
				end)
			elseif time < expire and not broken and cooldown == 0 and user:input_has(Input.Pressed.Use) then
				pawn_animation:set_state("WIND-UP")
				pawn_animation:on_complete(function()
					spawn_cut(user, props, self:get_tile(self:facing(), 1))
					pawn_animation:set_state("ATTACK")
					pawn_animation:on_complete(function()
						pawn_animation:set_state("DEFAULT")
						pawn_animation:set_playback(Playback.Loop)
					end)
				end)
				cooldown = heat
			end
		end

		pawn.on_delete_func = function(self)
			pawn:erase()
		end

		Resources.play_audio(SPAWN_SFX)
		Field.spawn(pawn, target_tile)
	end

	return action
end
