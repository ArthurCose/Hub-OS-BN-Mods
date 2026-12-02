---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("navi_toad.png")
local NAVI_ANIM_PATH = _folder_path .. ("navi_toad.animation")
local NAVI_SHADOW = bn_assets.load_texture("navi_shadow.png")

local SPELL_TEXTURE = bn_assets.load_texture("melody.png")
local SPELL_ANIMATION_PATH = bn_assets.fetch_animation_path("melody.animation")

local SING_SFX = bn_assets.load_audio("toad_recital.ogg")

local function create_spell(team, direction, hit_props)
  local spell = Spell.new(team)
  spell:set_never_flip()
  spell:set_hit_props(hit_props)
  spell:set_texture(SPELL_TEXTURE)

  local animation = spell:animation()
  animation:load(SPELL_ANIMATION_PATH)
  animation:set_state("DEFAULT")
  animation:on_frame(2, function()
    local current_tile = spell:current_tile()
    local x = current_tile:x()
    local y = current_tile:y()

    local characters = Field.find_nearest_characters(spell, function(c)
      local target_x = c:current_tile():x()

      if direction == Direction.Right and target_x <= x then
        return false
      end

      if direction == Direction.Left and target_x >= x then
        return false
      end

      return c:hittable() and c:team() ~= team
    end)

    local target_character = characters[1]
    local y_direction = Direction.None

    if target_character then
      local target_y = target_character:current_tile():y()

      if target_y < y then
        y_direction = Direction.Up
      elseif target_y > y then
        y_direction = Direction.Down
      end
    end

    local tile = spell:get_tile(Direction.join(direction, y_direction), 1)

    if tile then
      local next_spell = create_spell(team, direction, hit_props)
      Field.spawn(next_spell, tile)
    end
  end)

  animation:on_complete(function()
    spell:delete()
  end)

  spell.on_spawn_func = function()
    spell:attack_tile()
  end

  spell.on_collision_func = function()
    spell:delete()
  end

  return spell
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	return ChipNaviLib.create_action(user, function(action, navi)
		-- decorate navi
		navi:set_texture(NAVI_TEXTURE)
    navi:set_shadow(NAVI_SHADOW)

		local navi_animation = navi:animation()
		navi_animation:load(NAVI_ANIM_PATH)

		-- hole panel check
		if not navi:current_tile():is_walkable() then
			return
		end

		-- add steps

		local attack_step = action:create_step()
		attack_step.on_update_func = function()
			-- we want the on_update_func for this step to run once
			-- other callbacks will handle updating + ending the step
			attack_step.on_update_func = nil

			navi_animation:set_state("CHARACTER_IDLE")

			navi_animation:on_complete(function()
				navi_animation:set_state("CHARACTER_SING")
				navi_animation:set_playback(Playback.Once)

				Resources.play_audio(SING_SFX)

				attack_step:complete_step()

				local direction = user:facing()
				local tile = user:get_tile(direction, 1)

				if tile then
					local hit_props = HitProps.from_card(props, user:context())
					local spell = create_spell(user:team(), direction, hit_props)
					Field.spawn(spell, tile)
				end
			end)
		end

		-- delay before disappearing
		local end_delay_step = action:create_step()
		local end_timer = 60
		end_delay_step.on_update_func = function()
			end_timer = end_timer - 1

			if end_timer <= 0 then
				end_delay_step:complete_step()
			end
		end
	end)
end
