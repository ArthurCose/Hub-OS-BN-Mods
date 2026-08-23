---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")

---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = bn_assets.load_texture("navi_elementman.png")
local NAVI_ANIM_PATH = bn_assets.fetch_animation_path("navi_elementman.animation")

local NAVI_PALETTE_NULL = bn_assets.load_texture("palette_elementman_null.png")
local NAVI_PALETTE_FIRE = bn_assets.load_texture("palette_elementman_fire.png")
local NAVI_PALETTE_WOOD = bn_assets.load_texture("palette_elementman_wood.png")
local NAVI_PALETTE_ELEC = bn_assets.load_texture("palette_elementman_elec.png")
local NAVI_PALETTE_AQUA = bn_assets.load_texture("palette_elementman_aqua.png")

local FIRE_SPELL_TEXTURE = bn_assets.load_texture("meteor.png")
local AQUA_SPELL_TEXTURE = bn_assets.load_texture("battle_shine.png")
local ELEC_SPELL_TEXTURE = bn_assets.load_texture("bn3_lightning.png")
local WOOD_SPELL_TEXTURE = Resources.load_texture("wood_tower.png")
local RING_EXPLOSION_TEXTURE = bn_assets.fetch_animation_path("ring_explosion.png")

local FIRE_SPELL_ANIM_PATH = bn_assets.fetch_animation_path("meteor.animation")
local AQUA_SPELL_ANIM_PATH = bn_assets.fetch_animation_path("battle_shine.animation")
local ELEC_SPELL_ANIM_PATH = bn_assets.fetch_animation_path("bn3_lightning.animation")
local WOOD_SPELL_ANIM_PATH = "wood_tower.animation"
local RING_EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("ring_explosion.animation")

local ATTACK_SELECT_AUDIO = bn_assets.load_audio("elementman_panel_change.ogg")
local FIRE_ATTACK_AUDIO = bn_assets.load_audio("meteor.ogg")
local ELEC_ATTACK_AUDIO = bn_assets.load_audio("elementman_thunder.ogg")
local WOOD_ATTACK_AUDIO = bn_assets.load_audio("wood_tower2.ogg")
local COLOR_CHANGE_AUDIO = bn_assets.load_audio("elementman_color_change.ogg")
local SET_GRASS_AUDIO = bn_assets.load_audio("grass.ogg")
local SET_ICE_AUDIO = bn_assets.load_audio("panel_change_finish.ogg")

local APPEAR_AUDIO = bn_assets.load_audio("appear.ogg")

local function create_impact_explosion(tile, team)
	local explosion = Spell.new(team)
	explosion:set_texture(RING_EXPLOSION_TEXTURE)
	explosion:set_layer(-2)

	local new_anim = explosion:animation()
	new_anim:load(RING_EXPLOSION_ANIM_PATH)
	new_anim:set_state("DEFAULT")
	new_anim:on_complete(function()
		explosion:erase()
	end)

	explosion.on_spawn_func = function()
		Field.shake(5, 18)
	end

	Field.spawn(explosion, tile)
end

---@param user Entity
---@param hit_props HitProps
---@param on_complete fun()
local function spawn_meteor(user, hit_props, spawn_tile, on_complete)
	local meteor = Spell.new(user:team())
	meteor:set_facing(user:facing())
	meteor:set_hit_props(hit_props)
	meteor:set_tile_highlight(Highlight.Flash)
	meteor:set_texture(FIRE_SPELL_TEXTURE)

	local anim = meteor:animation()
	anim:load(FIRE_SPELL_ANIM_PATH)
	anim:set_state("DEFAULT")
	meteor:sprite():set_layer(-2)

	Resources.play_audio(FIRE_ATTACK_AUDIO)

	local vel_x = 14
	local vel_y = 14

	if user:facing() == Direction.Left then
		vel_x = -vel_x
	end

	meteor:set_offset(-vel_x * 8, -vel_y * 8)

	meteor.on_update_func = function()
		local offset = meteor:offset()
		if offset.y < 0 then
			meteor:set_offset(offset.x + vel_x, offset.y + vel_y)
			return
		end

		local tile = meteor:current_tile()

		if tile:is_walkable() then
			meteor:attack_tile()
			create_impact_explosion(tile, meteor:team())
		end

		meteor:delete()
	end

	meteor:on_erase(on_complete)

	Field.spawn(meteor, spawn_tile)
end

---@param user Entity
---@param hit_props HitProps
---@param tile Tile
---@param on_complete fun()
local function spawn_ice_attack(user, hit_props, tile, on_complete)
	local spell = Spell.new(user:team())
	spell:set_hit_props(hit_props)
	spell:set_texture(AQUA_SPELL_TEXTURE)

	local anim = spell:animation()
	anim:load(AQUA_SPELL_ANIM_PATH)
	anim:set_state("SHINE_LONG")
	anim:on_complete(function()
		spell:delete()
	end)

	spell.on_spawn_func = function()
		tile:set_state(TileState.Ice)
		Resources.play_audio(SET_ICE_AUDIO, AudioBehavior.NoOverlap)
	end

	spell.on_update_func = function(spell)
		spell:attack_tile()
	end

	spell:on_erase(on_complete)

	Field.spawn(spell, tile)
end

---@param user Entity
---@param hit_props HitProps
---@param tiles Tile[]
---@param index number
---@param on_complete fun()
local function spawn_lightning(user, hit_props, tiles, index, on_complete)
	local tile = tiles[index]

	local lightning = Spell.new(user:team())
	lightning:set_hit_props(hit_props)
	lightning:set_texture(ELEC_SPELL_TEXTURE)

	local anim = lightning:animation()
	anim:load(ELEC_SPELL_ANIM_PATH)
	anim:set_state("DEFAULT")
	anim:on_complete(function()
		lightning:hide()
	end)

	lightning.on_spawn_func = function()
		Resources.play_audio(ELEC_ATTACK_AUDIO)
		if tile:can_set_state(TileState.Broken) then
			tile:set_state(TileState.Broken)
		elseif tile:can_set_state(TileState.Cracked) then
			tile:set_state(TileState.Cracked)
		end
	end

	local lifetime = 17

	lightning.on_update_func = function()
		lightning:attack_tile()

		if lifetime > 0 then
			lifetime = lifetime - 1
			return
		end

		lightning:delete()
	end

	lightning:on_erase(function()
		index = index + 1

		if index > #tiles then
			on_complete()
			return
		end

		spawn_lightning(user, hit_props, tiles, index, on_complete)
	end)

	Field.spawn(lightning, tile)
end

---@param user Entity
---@param hit_props HitProps
---@param spawn_tile Tile
---@param on_complete fun()
local function spawn_tower(user, hit_props, spawn_tile, on_complete)
	local tower = Spell.new(user:team())
	tower:set_facing(user:facing())
	tower:set_hit_props(hit_props)

	tower:set_texture(WOOD_SPELL_TEXTURE)
	tower:set_offset(0, 6)

	local anim = tower:animation()
	anim:load(WOOD_SPELL_ANIM_PATH)
	anim:set_state("SPAWN")

	-- spawn chaining is just to spawn it at the next tile ahead
	local SPAWN_DELAY = 16

	local spawn_counter = 0

	tower.on_update_func = function()
		spawn_counter = spawn_counter + 1

		if spawn_counter == SPAWN_DELAY then
			local tile = tower:get_tile(tower:facing(), 1)

			-- also stop if the next tile is broken or a hole
			if tile and tile:is_walkable() then
				spawn_tower(user, hit_props, tile, on_complete)
			else
				on_complete()
			end
		end

		tower:attack_tile()
	end

	anim:on_complete(function()
		anim:set_state("DESPAWN")
		anim:on_complete(function()
			tower:erase()
		end)
	end)

	tower.on_spawn_func = function()
		Resources.play_audio(WOOD_ATTACK_AUDIO)
	end

	Field.spawn(tower, spawn_tile)
end

---@param user Entity
---@param props CardProperties
---@param on_complete fun() called at least one time
local function create_attack(user, props, on_complete)
	local hit_props = HitProps.from_card(props, user:context())

	if hit_props.element == Element.Fire then
		local spawned_meteor = false

		Field.find_nearest_characters(user, function(character)
			if not user:is_team(character) then
				local destination_tile = character:current_tile()
				spawn_meteor(user, hit_props, destination_tile, on_complete)

				spawned_meteor = true
			end

			return false
		end)

		if not spawned_meteor then
			on_complete()
		end
	elseif hit_props.element == Element.Aqua then
		local direction = user:facing()
		local tiles = {
			user:get_tile(Direction.join(direction, Direction.Up), 1),
			user:get_tile(direction, 1),
			user:get_tile(Direction.join(direction, Direction.Down), 1)
		}

		hit_props.flags = hit_props.flags | Hit.Freeze
		hit_props.status_durations[Hit.Freeze] = Hit.duration_for(Hit.Freeze, 1)

		for i = 1, #tiles, 1 do
			local tile = tiles[i]

			if tile and not tile:is_edge() then
				spawn_ice_attack(user, hit_props, tile, on_complete)
			end
		end

		if #tiles == 0 then
			on_complete()
		end
	elseif hit_props.element == Element.Elec then
		local direction = user:facing()
		local destination_tile = user:get_tile(direction, 3)

		if destination_tile == nil or destination_tile:is_edge() then
			on_complete()
			return
		end

		local tiles = {}

		local x = destination_tile:x()

		for y = 0, Field.height() - 1, 1 do
			local tile = Field.tile_at(x, y)

			if tile and not tile:is_edge() then
				table.insert(tiles, tile)
			end
		end

		spawn_lightning(user, hit_props, tiles, 1, on_complete)
	elseif hit_props.element == Element.Wood then
		Field.find_tiles(function(tile)
			if tile:is_walkable() then
				tile:set_state(TileState.Grass)
				Resources.play_audio(SET_GRASS_AUDIO, AudioBehavior.NoOverlap)
			end

			return false
		end)

		local direction = user:facing()
		local tile_ahead = user:get_tile(direction, 1)

		if tile_ahead then
			hit_props.flags = hit_props.flags & ~Hit.Flash

			spawn_tower(user, hit_props, tile_ahead, on_complete)
		else
			on_complete()
		end
	end
end

local ELEMENT_LIST = { Element.Fire, Element.Aqua, Element.Elec, Element.Wood }
local PALETTE_LIST = { NAVI_PALETTE_FIRE, NAVI_PALETTE_AQUA, NAVI_PALETTE_ELEC, NAVI_PALETTE_WOOD }

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_MOVE")
	action:set_lockout(ActionLockout.new_sequence())

	local name = props.short_name
	local original_timer = 16

	if string.find(name, "\u{e000}") then
		original_timer = 14
	elseif string.find(name, "\u{e001}") then
		original_timer = 12
	end

	action.on_execute_func = function()
		local previously_visible = user:sprite():visible()

		local direction = user:facing()

		-- create navi
		local navi = Artifact.new(user:team())

		local navi_sprite = navi:sprite()
		navi:set_facing(direction)
		navi_sprite:set_texture(NAVI_TEXTURE)

		local navi_animation = navi:animation()
		navi_animation:load(NAVI_ANIM_PATH)
		navi:set_palette(NAVI_PALETTE_NULL)

		Field.spawn(navi, user:current_tile())

		-- create element wheel
		local wheel = navi_sprite:create_node()
		wheel:copy_from(navi_sprite)
		wheel:set_layer(2)

		local wheel_animation = Animation.new()
		wheel_animation:copy_from(navi_animation)
		wheel_animation:set_state("WHEEL_MOVE", { { 4, 1 }, { 3, 1 }, { 2, 1 }, { 1, 1 } })

		navi.on_update_func = function()
			if wheel:visible() then
				wheel_animation:update()
				wheel_animation:apply(wheel)
			end
		end

		-- create steps

		local spawn_in_step = action:create_step()
		spawn_in_step.on_update_func = function()
			spawn_in_step.on_update_func = nil

			ChipNaviLib.swap_in(navi, user, function()
				Resources.play_audio(APPEAR_AUDIO)

				if not navi:current_tile():is_walkable() then
					-- fail if navi is on a hole tile
					ChipNaviLib.swap_in(user, navi, function()
						action:end_action()
					end)

					return
				end

				navi_animation:set_state("CHARACTER_IDLE")
				wheel_animation:set_state("WHEEL_IDLE")
				wheel_animation:set_playback(Playback.Loop)
				wheel:set_palette(navi:palette())

				spawn_in_step:complete_step()
			end)
		end

		local input_step = action:create_step()
		local list_index = 0
		local cycles = 0
		local color_timer = original_timer
		local can_select_color = false
		input_step.on_update_func = function()
			if cycles == 20 then
				input_step:complete_step()

				-- list_index = math.random(1, 4)
				-- navi:set_palette(PALETTE_LIST[list_index])
				return
			end

			color_timer = color_timer - 1

			if color_timer == 4 then
				Resources.play_audio(COLOR_CHANGE_AUDIO)
			end

			if color_timer == 0 then
				color_timer = original_timer

				list_index = (list_index % #ELEMENT_LIST) + 1

				navi:set_palette(PALETTE_LIST[list_index])
				wheel:set_palette(navi:palette())

				can_select_color = true
				cycles = cycles + 1
			end

			if can_select_color and user:input_has(Input.Pressed.Use) then
				input_step:complete_step()
			end
		end

		local attack_step = action:create_step()
		attack_step.on_update_func = function()
			attack_step.on_update_func = nil

			Resources.play_audio(ATTACK_SELECT_AUDIO)
			navi_animation:set_state("ARMS_RAISE")

			wheel_animation:set_state("WHEEL_RAISE")
			wheel_animation:set_playback(Playback.Once)
			wheel_animation:update()

			wheel_animation:apply(wheel)

			navi_animation:on_complete(function()
				navi_animation:set_state("ARMS_LOOP")

				wheel_animation:set_state("WHEEL_LOOP")
				wheel_animation:update()
				wheel_animation:apply(wheel)

				navi_animation:on_complete(function()
					navi_animation:set_state("ARMS_SWING")

					wheel_animation:set_state("WHEEL_SWING")
					wheel_animation:update()
					wheel_animation:apply(wheel)

					navi_animation:on_complete(function()
						props.element = ELEMENT_LIST[list_index]
						create_attack(user, props, function()
							attack_step:complete_step()
						end)
					end)
				end)
			end)
		end

		local end_step = action:create_step()
		local end_delay_timer = 50
		end_step.on_update_func = function()
			if end_delay_timer > 0 then
				end_delay_timer = end_delay_timer - 1
				return
			end

			end_step.on_update_func = nil

			wheel_animation:set_state("WHEEL_MOVE", { { 1, 1 }, { 2, 1 }, { 3, 1 } })
			ChipNaviLib.swap_in(user, navi, function()
				end_step:complete_step()
			end)
		end

		action.on_action_end_func = function()
			user:sprite():set_visible(previously_visible)
			navi:erase()
		end
	end

	return action
end
