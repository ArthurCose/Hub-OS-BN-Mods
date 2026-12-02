local bn_assets = require("BattleNetwork.Assets")
local battle_helpers = require("Battle.Helpers")

-- CONFIG: Adjust these values to change shooting speed
local CONFIG = {
	SHOT_COUNT = 3,
	FIRST_SHOT_DELAY = 7,  -- frames before first shot
	SHOT_INTERVAL = 11,     -- frames between each shot
	FINAL_DELAY = 12,       -- frames after last shot
}

local BUSTER_TEXTURE = Resources.load_texture("bow.png")
local ARROW_TEXTURE = Resources.load_texture("spell.png")
local ARROW_SHADOW_TEXTURE = Resources.load_texture("arrow_shadow.png")

local SHOOT = Resources.load_audio("arrow_shoot.ogg")
local HIT = Resources.load_audio("hit.ogg")

local function create_projectile(user, props, tile)
	local spell = Spell.new(user:team())
	spell:set_facing(user:facing())
	local hit_props = HitProps.from_card(props, user:context(), Drag.new(user:facing(), 2))
	spell:set_hit_props(hit_props)
	spell:set_tile_highlight(Highlight.Solid)
	spell:set_texture(ARROW_TEXTURE)

	-- Create arrow shadow that stays on ground
	local shadow = Artifact.new()
	shadow:set_facing(user:facing())
	shadow:set_texture(ARROW_SHADOW_TEXTURE) -- Use shadow texture
	
	-- Shadow sprite setup
	local shadow_sprite = shadow:sprite()
	shadow_sprite:set_layer(-2) -- Above highlights but below arrow
	shadow_sprite:set_offset(0, 0) -- Force shadow sprite to ground level
	
	-- Shadow animation
	local shadow_animation = shadow:animation()
	shadow_animation:load("arrow.animation")
	shadow_animation:set_state("DEFAULT")

	-- Use layering to draw on top of enemies
	local sprite = spell:sprite()
	sprite:set_layer(-1)

	-- obtain and set up the animatino so it knows how to draw
	-- instead of just using the entire sprite sheet
	local animation = spell:animation()
	animation:load("spell.animation")
	animation:set_state("ARROW")

	local buster_point = user:animation():get_point("BUSTER")
	local origin = user:sprite():origin()
	local fire_x = buster_point.x - origin.x
	local fire_y = buster_point.y - origin.y

	-- Move arrow back by 4 pixels towards the bow
	if user:facing() == Direction.Right then
		fire_x = fire_x - 8
	else
		fire_x = fire_x + 8
	end

	spell:set_offset(fire_x, fire_y)
	-- Shadow always stays at ground level, matching arrow's horizontal position
	shadow:set_elevation(0)
	shadow:set_offset(fire_x, 0)

	-- Determine if we hit anything
	local astop = false
	local hitter = false
	local cond = false
	local time = 0
	local dest = spell:current_tile()

	-- Simple sliding projectile: damage on contact, no stun/root interactions
	spell.on_update_func = function(self)
		-- apply damage on the current tile each update
		self:attack_tile()

		-- determine next tile in facing direction
		local dest = self:get_tile(self:facing(), 1)
		if not dest then
			self:delete()
			return
		end

		-- slide quickly to the next tile (lower duration = faster)
		if not self:is_moving() then
			self:slide(dest, 2)
			-- Move shadow to follow arrow horizontally, but keep on ground
			if shadow and not shadow:will_erase_eof() then
				shadow:slide(dest, 2, function()
					-- Force shadow to stay at ground level
					shadow:set_elevation(0)
					local arrow_offset = self:offset()
					shadow:set_offset(arrow_offset.x, 0)
				end)
			end
		end
	end

	-- Store original damage for bubble bonus calculation
	local base_damage = hit_props.damage

	spell.on_attack_func = function(self, other)
		-- optional impact sound, then remove the projectile
		Resources.play_audio(HIT, AudioBehavior.NoOverlap)
		
		-- Create hit effects based on conditions
		local hit_offset_x = math.random(-8, 8)
		local hit_offset_y = math.random(-8, 8) - 25
		
		-- Always show spark effect
		local spark_fx = bn_assets.HitParticle.new("SPARK_1", hit_offset_x, hit_offset_y)
		spark_fx:sprite():set_layer(-10)
		Field.spawn(spark_fx, self:current_tile())
		
		self:delete()
	end

	spell.on_delete_func = function(self) 
		-- Clean up shadow when arrow is deleted
		if shadow and not shadow:will_erase_eof() then
			shadow:erase()
		end
		spell:erase() 
	end

	Field.spawn(spell, tile)
	Field.spawn(shadow, tile)
end

function card_init(user, props)
	local action = Action.new(user, "CHARACTER_SHOOT")
	action:set_lockout(ActionLockout.new_sequence())

	-- Create bow attachment once
	local buster, bow_anim
	
	action.on_execute_func = function(self, user)
		user:set_counterable(true)
		
		-- create bow attachment
		buster = self:create_attachment("BUSTER")
		local buster_sprite = buster:sprite()
		buster_sprite:set_texture(BUSTER_TEXTURE)
		buster_sprite:set_layer(-1)
		buster_sprite:use_root_shader()

		bow_anim = buster:animation()
		bow_anim:load("bow.animation")
		bow_anim:set_state("DEFAULT")
	end

	-- Single step that handles all shots
	local step = action:create_step()
	local frame_counter = 0
	local shots_fired = 0
	local next_shot_at = CONFIG.FIRST_SHOT_DELAY
	
	step.on_update_func = function()
		frame_counter = frame_counter + 1
		
		if frame_counter == next_shot_at and shots_fired < CONFIG.SHOT_COUNT then
			shots_fired = shots_fired + 1
			
			-- Play character shoot animation for each shot
			local user_anim = user:animation()
			user_anim:set_state("CHARACTER_SHOOT")
			user_anim:set_playback(Playback.Once)
			
			if bow_anim then
				bow_anim:set_state("DEFAULT")
				bow_anim:set_playback(Playback.Once)
			end
			
			Resources.play_audio(SHOOT)
			local spawn_tile = user:get_tile(user:facing(), 1)
			if spawn_tile then
				create_projectile(user, props, spawn_tile)
			end
			
			if shots_fired == 1 then
				user:set_counterable(false)
			end
			
			-- Schedule next shot (if any)
			if shots_fired < CONFIG.SHOT_COUNT then
				next_shot_at = frame_counter + CONFIG.SHOT_INTERVAL
			else
				-- All shots fired, wait final recovery then end
				next_shot_at = frame_counter + CONFIG.FINAL_DELAY
			end
		elseif shots_fired == CONFIG.SHOT_COUNT and frame_counter >= next_shot_at then
			-- Final recovery complete
			step:complete_step()
		end
	end

	action.on_action_end_func = function()
		user:set_counterable(false)
	end

	return action
end