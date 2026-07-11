---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("navi_tomahawk.png")
local NAVI_ANIM_PATH = _folder_path .. ("navi_tomahawk.animation")

local SLASH_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SLASH_ANIMATION_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")
local SLASH_SFX = bn_assets.load_audio("thawk_swing.ogg")
local APPEAR_AUDIO = bn_assets.load_audio("appear.ogg")

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())
	action:create_step()

	local end_timer = 60
	local end_timer_started = false
	local previously_visible

	local function create_slash(tile)
        local facing = user:facing()
        local tile = user:get_tile(facing, 1)

        if tile then
          local spell = Spell.new(user:team())
          spell:set_facing(facing)
          spell:set_texture(SLASH_TEXTURE)

          local spell_anim = spell:animation()
            spell_anim:load(SLASH_ANIMATION_PATH)
            spell_anim:set_state("TOMAHAWK_SWING")
            spell_anim:set_playback(Playback.Once)
			spell:set_hit_props(
              HitProps.from_card(props, user:context())
            )
            spell_anim:on_complete(function()
              spell:delete()
            end)

			---@param center Tile?
            local function attack_column(center)
              if not center then 
			    return end
              spell:attack_tile(center)
              local up = center:get_tile(Direction.Up, 1)
              if up then 
			    spell:attack_tile(up) end
              local down = center:get_tile(Direction.Down, 1)
              if down then 
			    spell:attack_tile(down) end
		    end

            spell.on_spawn_func = function()
              attack_column(spell:current_tile())
              attack_column(spell:get_tile(spell:facing(), 1))
			  Field.shake(5, 30)
            end

            Field.spawn(spell, tile)
		end
	end

	---@type Entity
	local navi
	---@type Animation
	local navi_animation

	action.on_execute_func = function(self, user)
		previously_visible = user:sprite():visible()
		local direction = user:facing()
		local start_x = 0

		if direction == Direction.Left then
			start_x = Field.width() - 1
		end

		-- Setup the navi's sprite and animation.
		-- Done separately from the actual state and texture assignments for a reason.
		-- We need this to be accessible by other local functions down below.
		navi = Artifact.new(user:team())

		local navi_sprite = navi:sprite()

	    local spawn_tile = user:current_tile()

		navi:set_facing(user:facing())
	    navi_sprite:set_texture(NAVI_TEXTURE)
		navi_animation = navi:animation()
	    navi_animation:load(NAVI_ANIM_PATH)
		navi:hide()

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

			navi_animation:on_complete(function()
			    navi_animation:set_state("PREPARE_SWING")
				navi_animation:set_playback(Playback.Loop)

				navi_animation:on_frame(8, function()
					navi_animation:set_state("TOMAHAWK_SWING")
					navi_animation:on_frame(3, function()
					  end_timer_started = true

                      Resources.play_audio(SLASH_SFX)
				      create_slash()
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