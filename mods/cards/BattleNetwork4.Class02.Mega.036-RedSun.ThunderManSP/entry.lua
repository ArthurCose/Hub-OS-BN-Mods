---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("navi_thunderman_sp.png")
local NAVI_ANIM_PATH = _folder_path .. ("navi_thunderman_sp.animation")

local ELEC_SPELL_TEXTURE = bn_assets.load_texture("bn3_lightning.png")
local ELEC_SPELL_ANIM_PATH = bn_assets.fetch_animation_path("bn3_lightning.animation")

local ELEC_ATTACK_AUDIO = bn_assets.load_audio("thunderman_bolt.ogg")

local APPEAR_AUDIO = bn_assets.load_audio("appear.ogg")

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())
	action:create_step()

	local attacked = false
	local end_timer = 60
	local end_timer_started = false
	local previously_visible

	local function create_lightning(tiles, index)
		local tile = tiles[index]

		local spell = Spell.new(user:team())
		local spell_anim = spell:animation()

		spell:set_texture(ELEC_SPELL_TEXTURE)
		spell_anim:load(ELEC_SPELL_ANIM_PATH)
		spell_anim:set_state("DEFAULT")
		spell:set_hit_props(
			HitProps.new(
				props.damage,
				props.hit_flags,
				Element.Elec,
				user:context(),
				Drag.None
			)
		)

		spell_anim:on_complete(function()
			spell:hide()
		end)

		local spawn_delay = 22

		spell.on_spawn_func = function()
			Resources.play_audio(ELEC_ATTACK_AUDIO)
			if tile:can_set_state(TileState.Broken) then tile:set_state(TileState.Broken)
			elseif tile:can_set_state(TileState.Cracked) then tile:set_state(TileState.Cracked) end
		end

		spell.on_update_func = function(self)
			self:attack_tile()
			spawn_delay = spawn_delay - 1
			if spawn_delay > 0 then return end
			self:delete()
		end

		spell.on_delete_func = function(self)
			index = index + 1

			if index > #tiles then
				end_timer_started = true
				return
			end
			Field.spawn(create_lightning(tiles, index), tiles[index])

			self:erase()
		end

		return spell
	end

	---@type Entity
	local navi
	---@type Animation
	local navi_animation

	action.on_execute_func = function(self, user)
		previously_visible = user:sprite():visible()
		local direction = user:facing()
		local start_x = 0
		local list_index = 1

		if direction == Direction.Left then
			start_x = Field.width() - 1
		end

		-- Setup the navi's sprite and animation.
		-- Done separately from the actual state and texture assignments for a reason.
		-- We need this to be accessible by other local functions down below.
		navi = Artifact.new(user:team())

		local navi_sprite = navi:sprite()

	    local spawn_tile = user:current_tile()

		local function create_attack()
		    local destination_tile = user:get_tile(direction, 3)

			if destination_tile == nil or destination_tile:is_edge() then
				end_timer_started = true
				return
			end

			local tiles = {}

			local x = destination_tile:x()

			for y = 0, Field.height() - 1, 1 do
				local tile = Field.tile_at(x, y)
				if not tile or tile:is_edge() then goto continue end

				table.insert(tiles, tile)

				::continue::
			end

			if attacked == false then
				Field.spawn(create_lightning(tiles, 1), tiles[1])
				attacked = true
			end
		end

		navi:set_facing(user:facing())
	    navi_sprite:set_texture(NAVI_TEXTURE)
		navi_animation = navi:animation()
	    navi_animation:load(NAVI_ANIM_PATH)
		navi:hide()

	    ChipNaviLib.swap_in(navi, user, function()
			Resources.play_audio(APPEAR_AUDIO)
			
		    navi_animation:set_state("CHARACTER_IDLE")

			navi_animation:on_complete(function()
			    navi_animation:set_state("CHARACTER_CAST")

			    navi_animation:on_complete(function()
			    	navi_animation:set_state("CHARACTER_FLASH")
				    navi_animation:set_playback(Playback.Loop)

					navi_animation:on_frame(4, function()
					    create_attack()
					end)
			    end)
		    end)
	    end)

	    Field.spawn(navi, spawn_tile)
    end

	action.on_action_end_func = function()
		if previously_visible ~= nil then
			user:sprite():set_visible(previously_visible)
		end

		if navi and not navi:deleted() then
			navi:erase()
		end
	end

	action.on_update_func = function()
		if not end_timer_started then
			return
		end
		end_timer = end_timer - 1

		if end_timer == 0 then
			ChipNaviLib.swap_in(user, navi, function()
				action:end_action()
			end)
		end
	end

	return action
end