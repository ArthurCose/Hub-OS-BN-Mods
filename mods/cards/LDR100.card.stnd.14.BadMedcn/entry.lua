local bn_assets = require("BattleNetwork.Assets")

local BUSTER_TEXTURE = Resources.load_texture("medi.png")
local MEDI_TEXTURE = Resources.load_texture("medi_navi.png")

local AUDIO = bn_assets.load_audio("shrimpy.ogg")

local S_AUDIO = bn_assets.load_audio("dust_launch.ogg")

function card_init(actor, props)
	local action = Action.new(actor, "CHARACTER_SHOOT")

	local frame_sht = { { 1, 2 }, { 2, 2 }, { 3, 4 }, { 2, 14 } }
	
	local frame_times = { { 1, 2 }, { 1, 2 }, { 2, 4 }, { 2, 14 } }
	local meddy = false
	
	if props.hit_flags & Hit.NoCounter ~= 0 then
		meddy = true
		props.hit_flags = props.hit_flags & ~Hit.NoCounter
	end

	action:override_animation_frames(frame_sht)
	action:set_lockout(ActionLockout.new_animation())

	action.on_execute_func = function(self, user)
		user:set_counterable(true)

		local buster = self:create_attachment("BUSTER")
		if not meddy then
			buster:sprite():set_texture(BUSTER_TEXTURE)
		else
			buster:sprite():set_texture(MEDI_TEXTURE)
		end
		buster:sprite():set_layer(-1)

		local buster_anim = buster:animation()
		buster_anim:load("medi.animation")

		buster_anim:set_state("DEFAULT", frame_times)

		buster_anim:on_frame(3, function()
			user:set_counterable(false)

			create_wideshot(user, props, meddy, user:get_tile(user:facing(), 1))
		end)
	end
	return action
end

function create_wideshot(user, props, meddy, tile)
	local rng = math.random(1, 100)
	local hit_props = HitProps.from_card(
			props,
			context,
			Drag.None
		)
    
	if not meddy then 
		if rng >= 25 then
			hit_props.flags = hit_props.flags & ~Hit.Flash
		end

		rng = math.random(1, 100)
		
		if rng >= 50 then
			hit_props.flags = hit_props.flags & Hit.GuardPierce
		end

		rng = math.random(1, 100)

		if rng >= 90 then
			hit_props.flags = hit_props.flags | Hit.Freeze
		elseif rng >= 80 then
			hit_props.flags = hit_props.flags | Hit.Bubble
		elseif rng >= 70 then
			hit_props.flags = hit_props.flags | Hit.Paralyze
		elseif rng >= 60 then
			hit_props.flags = hit_props.flags | Hit.Root
		elseif rng >= 50 then
			hit_props.flags = hit_props.flags | Hit.VirusLDR
		end

		rng = math.random(1, 100)

		if rng >= 75 then
			hit_props.flags = hit_props.flags | Hit.Blind
		elseif rng >= 65 then
			hit_props.flags = hit_props.flags | Hit.Confuse
		end

		rng = math.random(1, 100)

		if rng <= 50 then
			hit_props.damage = (hit_props.damage / 4) * math.random(3, 6)
			rng = math.random(1, 100)
		end
	end
	
	local spell = Spell.new(user:team())
	spell:set_facing(user:facing())
	spell:set_hit_props(hit_props)

	local attacking = false
	spell:set_tile_highlight(Highlight.Flash)

	local anim = spell:animation()
	if not meddy then
		spell:set_texture(BUSTER_TEXTURE)
	else
		spell:set_texture(MEDI_TEXTURE)
	end

	spell._can_move_yet = false

	local buster_point = user:animation():get_point("BUSTER")
	local origin = user:sprite():origin()
	local fire_x = buster_point.x - origin.x
	local fire_y = buster_point.y - origin.y

	spell:set_offset(fire_x, fire_y)

	anim:load("medi.animation")
	anim:set_state("LOOP")
	anim:set_playback(Playback.Once)
	anim:on_complete(function()
		-- Allowed to attack
		attacking = true

		-- Allowed to move
		spell._can_move_yet = true

		Resources.play_audio(S_AUDIO)

		anim:set_playback(Playback.Loop)
	end)

	local move_speed_table = { 5, 4, 3, 2 }
	local move_index = 1

	spell.on_update_func = function(self)
		if not attacking then return end

		local tile = self:current_tile()

		self:attack_tile()

		rng = math.random(1, 100)

		if not meddy then	
			if rng >= 80 then
				tile:set_state(TileState.Poison)
			elseif rng < 80 and rng >= 70 then
				tile:set_state(TileState.Holy)
			elseif rng < 70 and rng >= 55 then
				tile:set_state(TileState.ShieldLDR)
			elseif rng < 55 and rng >= 40 then
				tile:set_state(TileState.SwordTrap)
			elseif rng < 40 and rng >= 25 then
				tile:set_state(TileState.SwordLDR)
			elseif rng < 25 and rng >= 10 then
				tile:set_state(TileState.SalveLDR)
			elseif rng < 10 and rng >= 5 then
				tile:set_state(TileState.Sol)
			elseif rng < 5 then
				tile:set_state(TileState.Eclipse)
			end
		end

		if self:is_sliding() == false and spell._can_move_yet == true then
			if tile:is_edge() then self:delete() end

			local dest = self:get_tile(spell:facing(), 1)

			self:slide(dest, move_speed_table[move_index], function()
				move_index = math.min(4, move_index + 1)
			end)
		end
	end

	spell.on_attack_func = function(self, other)
		local recov = bn_assets.Recovery.new(user, props.damage//2)
        Field.spawn(recov, user:current_tile())

		rng = math.random(1, 100)
		if not meddy then 
			if rng >= 70 then
				other:current_tile():set_state(TileState.Poison)
				other:get_tile(Direction.Up, 1):set_state(TileState.Poison)
				other:get_tile(Direction.Down, 1):set_state(TileState.Poison)
			elseif rng < 70 and rng >= 60 then
				other:current_tile():set_state(TileState.Holy)
				other:get_tile(Direction.Up, 1):set_state(TileState.Holy)
				other:get_tile(Direction.Down, 1):set_state(TileState.Holy)
			elseif rng < 60 and rng >= 45 then
				other:current_tile():set_state(TileState.ShieldLDR)
				other:get_tile(Direction.Up, 1):set_state(TileState.ShieldLDR)
				other:get_tile(Direction.Down, 1):set_state(TileState.ShieldLDR)
			elseif rng < 45 and rng >= 35 then
				other:current_tile():set_state(TileState.SwordTrap)
				other:get_tile(Direction.Up, 1):set_state(TileState.SwordTrap)
				other:get_tile(Direction.Down, 1):set_state(TileState.SwordTrap)
			elseif rng < 35 and rng >= 20 then
				other:current_tile():set_state(TileState.SwordLDR)
				other:get_tile(Direction.Up, 1):set_state(TileState.SwordLDR)
				other:get_tile(Direction.Down, 1):set_state(TileState.SwordLDR)
			elseif rng < 20 and rng >= 10 then
				other:current_tile():set_state(TileState.SalveLDR)
				other:get_tile(Direction.Up, 1):set_state(TileState.SalveLDR)
				other:get_tile(Direction.Down, 1):set_state(TileState.SalveLDR)
			elseif rng < 10 and rng >= 5 then
				other:current_tile():set_state(TileState.Sol)
				other:get_tile(Direction.Up, 1):set_state(TileState.Sol)
				other:get_tile(Direction.Down, 1):set_state(TileState.Sol)
			elseif rng < 5 then
				other:current_tile():set_state(TileState.Eclipse)
				other:get_tile(Direction.Up, 1):set_state(TileState.Eclipse)
				other:get_tile(Direction.Down, 1):set_state(TileState.Eclipse)
			end

			rng = math.random(1, 100)

			if rng >= 80 then
				user:current_tile():set_state(TileState.Poison)
				user:get_tile(Direction.Up, 1):set_state(TileState.Poison)
				user:get_tile(Direction.Down, 1):set_state(TileState.Poison)
			elseif rng < 80 and rng >= 70 then
				user:current_tile():set_state(TileState.Holy)
				user:get_tile(Direction.Up, 1):set_state(TileState.Holy)
				user:get_tile(Direction.Down, 1):set_state(TileState.Holy)
			elseif rng < 70 and rng >= 55 then
				user:current_tile():set_state(TileState.ShieldLDR)
				user:get_tile(Direction.Up, 1):set_state(TileState.ShieldLDR)
				user:get_tile(Direction.Down, 1):set_state(TileState.ShieldLDR)
			elseif rng < 55 and rng >= 45 then
				user:current_tile():set_state(TileState.SwordTrap)
				user:get_tile(Direction.Up, 1):set_state(TileState.SwordTrap)
				user:get_tile(Direction.Down, 1):set_state(TileState.SwordTrap)
			elseif rng < 45 and rng >= 30 then
				user:current_tile():set_state(TileState.SwordLDR)
				user:get_tile(Direction.Up, 1):set_state(TileState.SwordLDR)
				user:get_tile(Direction.Down, 1):set_state(TileState.SwordLDR)
			elseif rng < 30 and rng >= 10 then
				user:current_tile():set_state(TileState.SalveLDR)
				user:get_tile(Direction.Up, 1):set_state(TileState.SalveLDR)
				user:get_tile(Direction.Down, 1):set_state(TileState.SalveLDR)
			elseif rng < 10 and rng >= 5 then
				user:current_tile():set_state(TileState.Sol)
				user:get_tile(Direction.Up, 1):set_state(TileState.Sol)
				user:get_tile(Direction.Down, 1):set_state(TileState.Sol)
			elseif rng < 5 then
				user:current_tile():set_state(TileState.Eclipse)
				user:get_tile(Direction.Up, 1):set_state(TileState.Eclipse)
				user:get_tile(Direction.Down, 1):set_state(TileState.Eclipse)
			end
		end

		spell:delete()
	end

	spell.on_delete_func = function(self)
		self:erase()
	end

	spell.can_move_to_func = function(tile)
		return spell._can_move_yet
	end

	spell.on_spawn_func = function()
		Resources.play_audio(AUDIO)
	end

	Field.spawn(spell, tile)
end