---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local BREAK_BEAM_ANIM = "break_beam.animation"
local LASER_ANIM = "laser.animation"

-- Source width (px) of the LASER_LOOP frame. Used to stretch the beam so it
-- reaches the far edge on large maps instead of stopping ~5 tiles out.
local BASE_BEAM_WIDTH = 228

local break_beam_texture = Resources.load_texture("break_beam.png")
local laser_texture = Resources.load_texture("laser.png")
local IMPACT_TEXTURE = bn_assets.load_texture("shield_impact.png")
local IMPACT_ANIM_PATH = bn_assets.fetch_animation_path("shield_impact.animation")

local SPAWN_SFX = bn_assets.load_audio("obstacle_spawn.ogg")
local shield_impact_sfx = bn_assets.load_audio("guard.ogg")
local execute_sfx = bn_assets.load_audio("shield&reflect.ogg")
local clock_move_sfx = Resources.load_audio("clock_move.ogg")
local beam_sfx = Resources.load_audio("beam.ogg")

-- =====================================================================
-- Tuning config -- edit these to line the beam up with the gun art.
-- =====================================================================
local CONFIG = {
	-- Frames the target tile flashes before the gun appears (telegraph).
	telegraph_duration = 60,

	-- How long LASER_LOOP stays active (and deals damage) before LASER_END.
	laser_loop_duration = 120,

	-- Gun HP. It blocks everything except PierceGuard hits and Break-element
	-- hits; only those chip this health down and can destroy it.
	guard_health = 150,

	-- Muzzle alignment for the beam sprite relative to the gun tile.
	-- forward: + moves the beam the way the gun is aiming, - pulls it back.
	--          (facing-aware, so it behaves the same for either team)
	-- vertical: + moves the beam DOWN, - moves it UP.
	laser_offset_forward = 6,
	laser_offset_vertical = -16,
}

---@param tile Tile?
local function is_dest_valid(tile)
	-- Only require a walkable tile. We intentionally allow a tile occupied by
	-- an enemy (is_reserved) -- the obstacle still spawns and shoves them off
	-- when its hitbox appears.
	return tile and tile:is_walkable()
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_IDLE")
	action:set_lockout(ActionLockout.new_sequence())

	action.on_execute_func = function()
		local facing = user:facing()
		local spawn_tile = user:get_tile(facing, 1)

		-- `not spawn_tile or` also narrows spawn_tile to non-nil for the rest
		-- of the function (silences the "possibly nil" analyzer warning).
		if not spawn_tile or not is_dest_valid(spawn_tile) then
			return
		end

		local team = user:team()

		-- Spawns the gun/emitter obstacle (break_beam.png): it appears, fires,
		-- and vanishes. Guarded so only PierceGuard/Break hits damage it. Only
		-- created AFTER the telegraph, so the tile is passable until then.
		local function spawn_gun()
			local gun = Obstacle.new(team)
			-- No set_owner: an entity can only own one obstacle, so claiming the
			-- user would evict the previously-summoned gun. Leaving it unowned
			-- lets several guns coexist. (Team is set by Obstacle.new; laser
			-- damage is attributed via user:context() when it fires.)
			gun:set_facing(facing)
			gun:set_height(45)
			gun:set_health(CONFIG.guard_health)
			gun:enable_hitbox(true)

			local gun_sprite = gun:sprite()
			gun_sprite:set_texture(break_beam_texture)

			local gun_anim = gun:animation()
			gun_anim:load(BREAK_BEAM_ANIM)
			gun_anim:set_state("SPAWN")
			gun_anim:apply(gun_sprite)

			-- Lifecycle state shared across the callbacks below.
			local clock_looping = true -- loop clock_move during spawn/despawn
			local despawning = false
			local active_laser = nil
			local start_despawn -- forward declaration (defined below)

			-- Shows the shield_impact effect on the gun when it blocks a hit.
			-- Guarded by impact_active so a continuous attack (hitting every
			-- frame) shows one impact at a time instead of a stack of them.
			local impact_active = false
			local function spawn_block_impact()
				if impact_active then
					return
				end
				impact_active = true

				local fx = Artifact.new(team)
				fx:set_facing(facing)
				-- Random spot along the gun's body height, so repeated blocks
				-- flicker the impact up and down instead of always centering.
				fx:set_offset(0, -math.random(0, gun:height()))

				local fx_sprite = fx:sprite()
				fx_sprite:set_texture(IMPACT_TEXTURE)

				local fx_anim = fx:animation()
				fx_anim:load(IMPACT_ANIM_PATH)
				fx_anim:set_state("DEFAULT")
				fx_anim:apply(fx_sprite)
				fx_anim:on_complete(function()
					impact_active = false
					fx:erase()
				end)

				Field.spawn(fx, gun:current_tile())
			end

			-- Guard: block every hit except PierceGuard flag or Break element.
			-- A blocked hit takes no damage and plays the shield sounds; a
			-- PierceGuard/Break hit passes through and chips the gun's health.
			local defense_rule = DefenseRule.new(DefensePriority.Body, DefenseOrder.Always)
			defense_rule.defense_func = function(defense, attacker, defender, hit_props)
				local pierces = (hit_props.flags & Hit.PierceGuard) ~= 0
				local breaks = hit_props.element == Element.Break
					or hit_props.secondary_element == Element.Break

				if pierces or breaks then
					-- PierceGuard/Break chips health. The hit that would break
					-- it skips straight to DESPAWN instead of an abrupt death:
					-- block the lethal damage so the engine doesn't delete it,
					-- and remove it ourselves via the despawn animation.
					if hit_props.damage >= gun:health() then
						defense:block_damage()
						start_despawn()
					end
					return -- otherwise let the damage chip its health
				end

				-- Blocked.
				Resources.play_audio(shield_impact_sfx, AudioBehavior.NoOverlap)
				Resources.play_audio(execute_sfx, AudioBehavior.NoOverlap)
				spawn_block_impact()
				defense:block_damage()
			end
			gun:add_defense_rule(defense_rule)

			-- Loop clock_move.ogg while spawning/despawning. play_audio has no
			-- stop handle, so we re-issue it each frame with NoOverlap: it only
			-- restarts once the prior instance ends (a seamless loop) and stops
			-- as soon as we stop re-issuing (clock_looping = false).
			gun.on_update_func = function()
				if clock_looping then
					Resources.play_audio(clock_move_sfx, AudioBehavior.NoOverlap)
				end
			end

			-- Pause animations during time freeze. Entity on_update is already
			-- skipped while frozen, but the engine keeps advancing animations,
			-- which lets the gun/beam play through a time-freeze. A Battle
			-- lifetime component still ticks while frozen, and Animation:pause()
			-- suppresses the automatic updates, so we freeze them here and
			-- resume once time is running again.
			local freeze_watch = gun:create_component(Lifetime.Battle)
			freeze_watch.on_update_func = function()
				local frozen = TurnGauge.frozen()
				if frozen then
					gun_anim:pause()
				else
					gun_anim:resume()
				end
				if active_laser and not active_laser:deleted() then
					local laser_anim = active_laser:animation()
					if frozen then
						laser_anim:pause()
					else
						laser_anim:resume()
					end
				end
			end

			-- Plays DESPAWN then removes the gun. Safe to call from any phase
			-- (spawn, firing, laser); guarded so it only runs once. Used for
			-- both the graceful end and an early break.
			function start_despawn()
				if despawning then
					return
				end
				despawning = true

				-- Cut the beam short if it's still firing.
				if active_laser and not active_laser:deleted() then
					active_laser:erase()
				end

				clock_looping = true -- loop clock during DESPAWN
				gun_anim:set_state("DESPAWN")
				gun_anim:set_playback(Playback.Once)
				gun_anim:apply(gun_sprite)
				gun_anim:on_complete(function()
					clock_looping = false
					gun:erase()
				end)
			end

			-- Fires the beam once the gun reaches FIRE_LOOP.
			local function fire_laser()
				Resources.play_audio(beam_sfx)

				local laser = Spell.new(gun:team())
				active_laser = laser
				laser:set_facing(facing)
				laser:set_hit_props(
					HitProps.from_card(props, user:context(), Drag.None)
				)

				local laser_sprite = laser:sprite()
				laser_sprite:set_texture(laser_texture)
				-- The horizontal offset does NOT auto-mirror with facing here, so
				-- flip it by hand: negate the forward component when facing Left
				-- (the other team) to keep the muzzle in the same spot on both
				-- sides. Vertical is unaffected by a horizontal flip.
				local forward_sign = facing == Direction.Left and -1 or 1
				laser:set_offset(
					CONFIG.laser_offset_forward * forward_sign,
					CONFIG.laser_offset_vertical
				)

				local laser_anim = laser:animation()
				laser_anim:load(LASER_ANIM)
				laser_anim:set_state("LASER_START")
				laser_anim:apply(laser_sprite)

				-- Stretch the beam so it reaches the far edge even on huge maps.
				-- The sprite's origin sits at the muzzle, so scaling X only
				-- extends the far end forward. Count the walkable tiles ahead and
				-- scale to span them; never shrink below the art's natural size.
				local tile_w = gun:current_tile():width()
				local reach = 0
				local ahead = gun:get_tile(facing, 1)
				while ahead and not ahead:is_edge() do
					reach = reach + 1
					ahead = ahead:get_tile(facing, 1)
				end
				local scale_x = math.max(1, ((reach + 1) * tile_w) / BASE_BEAM_WIDTH)
				laser_sprite:set_scale(scale_x, 1)

				local phase = "start"
				local loop_frames = 0

				-- LASER_START finished -> hold on LASER_LOOP and start damaging.
				laser_anim:on_complete(function()
					laser_anim:set_state("LASER_LOOP")
					laser_anim:set_playback(Playback.Loop)
					laser_anim:apply(laser_sprite)
					phase = "loop"
				end)

				laser.on_update_func = function()
					-- Follow the gun; if it's gone, so is the beam.
					if gun:deleted() then
						laser:erase()
						return
					end

					if phase == "loop" then
						-- Sweep every tile ahead of the gun in its row.
						local tile = laser:get_tile(facing, 1)
						while tile and not tile:is_edge() do
							laser:attack_tile(tile)
							tile = tile:get_tile(facing, 1)
						end

						loop_frames = loop_frames + 1
						if loop_frames >= CONFIG.laser_loop_duration then
							phase = "ending"
							laser_anim:set_state("LASER_END")
							laser_anim:set_playback(Playback.Once)
							laser_anim:apply(laser_sprite)

							-- LASER_END finished -> graceful DESPAWN (which also
							-- erases this beam). The hitbox/guard stays active the
							-- whole time; the gun is removed once DESPAWN finishes.
							laser_anim:on_complete(function()
								start_despawn()
							end)
						end
					end
				end

				Field.spawn(laser, gun:current_tile())
			end

			-- Animation chain: SPAWN -> FIRE_START -> FIRE_LOOP (then fire).
			-- Each step bails if a break already sent the gun into DESPAWN.
			gun_anim:on_complete(function()
				if despawning then return end
				clock_looping = false -- SPAWN done, stop the clock loop
				gun_anim:set_state("FIRE_START")
				gun_anim:apply(gun_sprite)

				gun_anim:on_complete(function()
					if despawning then return end
					gun_anim:set_state("FIRE_LOOP")
					gun_anim:set_playback(Playback.Loop)
					gun_anim:apply(gun_sprite)
					fire_laser()
				end)
			end)

			Resources.play_audio(SPAWN_SFX)
			Field.spawn(gun, spawn_tile)

			-- If someone was standing on the tile when the hitbox appeared,
			-- shove them off. Push toward the tile-team's back edge (away from
			-- mid-field) -- a tile faces toward center, so reverse(tile:facing())
			-- points at their back wall. This knocks an enemy deeper into their
			-- own area instead of pulling them onto the caster's (occupied)
			-- tile. If that way is blocked (they're against the back edge or the
			-- tile's taken), shove them the other direction instead.
			local function landable(t)
				return t and not t:is_edge() and t:is_walkable() and not t:is_reserved()
			end
			local back_dir = Direction.reverse(spawn_tile:facing())
			local push_dest = spawn_tile:get_tile(back_dir, 1)
			if not landable(push_dest) then
				push_dest = spawn_tile:get_tile(spawn_tile:facing(), 1)
			end
			if landable(push_dest) then
				local occupants = spawn_tile:find_players(function() return true end)
				for _, c in ipairs(spawn_tile:find_characters(function() return true end)) do
					occupants[#occupants + 1] = c
				end
				for _, occupant in ipairs(occupants) do
					occupant:slide(push_dest, 8)
				end
			end
		end

		-- Telegraph: a non-blocking Artifact flashes the target tile for
		-- telegraph_duration frames. The player can still walk through the tile
		-- during this window; the gun (and its tile blocking) only appears once
		-- the flash finishes. Highlight is re-applied each frame, so simply not
		-- setting it after spawn clears it.
		--
		-- Runs on a Battle-lifetime component (which still ticks during time
		-- freeze) so the flash holds in place while frozen; the countdown only
		-- advances when time is actually running.
		local telegraph = Artifact.new(team)
		local telegraph_frames = 0
		local tele_comp = telegraph:create_component(Lifetime.Battle)
		tele_comp.on_update_func = function()
			if TurnGauge.frozen() then
				-- Hold the flash; don't advance the countdown.
				spawn_tile:set_highlight(Highlight.Flash)
				return
			end

			telegraph_frames = telegraph_frames + 1
			if telegraph_frames >= CONFIG.telegraph_duration then
				spawn_gun()
				telegraph:erase()
			else
				spawn_tile:set_highlight(Highlight.Flash)
			end
		end

		Field.spawn(telegraph, spawn_tile)
	end

	return action
end
