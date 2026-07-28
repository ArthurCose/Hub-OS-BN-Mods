local bn_assets = require("BattleNetwork.Assets")
local spell_texture = bn_assets.load_texture("boomer.png")
local spell_anim_path = bn_assets.fetch_animation_path("boomer.animation")
local spell_audio = bn_assets.load_audio("boomer.ogg")

function card_init(user, props)
	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_async(20))

	action.on_execute_func = function()
		local team = user:team()
		local facing = user:facing()

		-- find the start tile
		local spawn_tile

		if facing == Direction.Left then
			spawn_tile = Field.tile_at(Field.width() - 2, Field.height() - 2)
		else
			spawn_tile = Field.tile_at(1, Field.height() - 2)
		end

		if not spawn_tile then
			-- avoid creating a spell if we can't spawn it
			return
		end

		-- create the boomerang spell
		local spell = Spell.new(team)
		local drag = Drag.None

		if props.card_class == CardClass.Dark then
			drag = Drag.new(facing, 1)
		end

		spell:set_hit_props(HitProps.from_card(props, user:context(), drag))
		spell:set_texture(spell_texture)

		local spell_anim = spell:animation()
		spell_anim:load(spell_anim_path)
		spell_anim:set_state("DEFAULT")
		spell_anim:set_playback(Playback.Loop)

		spell.on_spawn_func = function()
			Resources.play_audio(spell_audio)
		end

		spell:set_facing(facing)

		local direction = facing
		spell.on_update_func = function()
			local tile = spell:current_tile()

			if tile:state() ~= TileState.Grass and tile:state() ~= TileState.Broken then
				tile:set_state(TileState.Grass)
			end

			spell:attack_tile()

			if spell:is_moving() then
				return
			end

			local next_tile = tile:get_tile(direction, 1)

			if not next_tile or next_tile:is_edge() then
				-- try moving up
				next_tile = tile:get_tile(Direction.Up, 1)
				direction = Direction.Up

				if not next_tile or next_tile:is_edge() then
					-- try moving in the opposite direction as our starting direction
					next_tile = tile:get_tile(spell:facing_away(), 1)
					direction = spell:facing_away()
				end
			end

			if not next_tile then
				spell:erase()
				return
			end

			spell:slide(next_tile, 5)
		end

		Field.spawn(spell, spawn_tile)
	end

	return action
end
