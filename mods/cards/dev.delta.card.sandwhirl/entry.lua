local bn_assets = require("BattleNetwork.Assets")
local require = ("BattleNetwork3.TileStates.Sand")

local fireball_texture = Resources.load_texture("nado.png")
local fireball_anim_path = "nado.animation"
local sfx = bn_assets.load_audio("north_wind.ogg")
local frame_data = { { 1, 8 }, { 2, 2 }, { 3, 2 }, { 4, 15 } }

function card_init(player, props)
	--Use frames with specific timing.


	local action = Action.new(player, "CHARACTER_SWING_HAND")

	action:set_lockout(ActionLockout.new_animation())
    action:override_animation_frames(frame_data)
	action.on_execute_func = function(self, user)
			local hit_props = HitProps.new(
			props.damage,
			props.hit_flags,
			props.element,
			user:context(),
			Drag.None)

		self:on_anim_frame(2, function()
			local hilt = self:create_attachment("HILT")
			local hilt_sprite = hilt:sprite()
			hilt_sprite:set_texture(user:texture())
			hilt_sprite:set_layer(-2)
			hilt_sprite:use_root_shader(true)

			local hilt_anim = hilt:animation()
			hilt_anim:copy_from(user:animation())
			hilt_anim:set_state("HAND")
			local spell1 = create_fireball(player, hit_props)
			Field.spawn(spell1, player:get_tile(player:facing(), 1))
		end)
		
	end

	return action
end

function create_fireball(player, props)
	-- Set the spell to use your team
	local spell = Spell.new(player:team())
    spell._active_tile = nil

	-- Use the facing to stop the spell being backwards if used at the edge of your area
	local direction = player:facing()
	spell:set_facing(direction)

	-- Make it look like a fireball
	spell:set_texture(fireball_texture)

	-- Set the hit properties
	spell:set_hit_props(props)

	-- Use layering to draw on top of enemies
	local sprite = spell:sprite()
	sprite:set_layer(-1)

	-- obtain and set up the animation so it knows how to draw
	-- instead of just using the entire sprite sheet
	local animation = spell:animation()
	animation:load(fireball_anim_path)
	animation:set_state("")
	animation:set_playback(Playback.Loop)
	
	local buster_point = player:animation():get_point("BUSTER")
	spell:set_offset(spell:offset().x, -15)

	-- Need the field to spawn stuff


	-- Determine if we hit anything
	spell._has_hit = false
	spell.on_update_func = function(self)
		-- get the tile.
		-- do this sort of thing to avoid calling the same functions over and over.
		local spell_tile = spell:current_tile()
		-- deal damage.
		spell_tile:attack_entities(self)
		  if spell._active_tile ~= spell:current_tile() then
    if spell._active_tile ~= nil then 
      spell._active_tile:set_state(TileState.Sand)
    end
    spell._active_tile = spell:current_tile()
  end
		-- If the tile is an edge and we're moving, say goodbye
		if spell_tile:is_edge() and self._slide_started then
			self:delete()
		end

		-- Obtain the destination tile.
		local dest = self:get_tile(spell:facing(), 1)

		-- Refer to self within slide using a variable
		local ref = self

		-- Only slide if we haven't hit anything yet
		if not self._has_hit then
			--Slide to the next tile at 5 frames per tile. It's meant to be fast.
			self:slide(dest, 10, function() ref.slide_started = true end)
		end
	end

	spell.on_collision_func = function(self, other)
        self._has_hit = true
        self:current_tile():set_state(TileState.Sand)
        self:erase()
    end

	-- Just return true so that no panel blocks it. Let it hit an enemy.
	spell.can_move_to_func = function(tile) return true end

	-- Play the audio from the global scope
	Resources.play_audio(sfx)

	return spell
end
