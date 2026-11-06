---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = bn_assets.load_texture("navi_knightman.grayscale.png")
local NAVI_PALETTE = bn_assets.load_texture("navi_knightman.palette.png")
local NAVI_ANIM_PATH = bn_assets.fetch_animation_path("navi_knightman.animation")

local NAVI_SHADOW = bn_assets.load_texture("navi_knightman_shadow.png")
local NAVI_SHADOW_ANIM_PATH = bn_assets.fetch_animation_path("navi_knightman_shadow.animation")

local MACE_TEXTURE = bn_assets.load_texture("navi_knightman_mace.png")
local MACE_ANIM_PATH = bn_assets.fetch_animation_path("navi_knightman_mace.animation")
local MACE_OVERLAY_ANIM_PATH = bn_assets.fetch_animation_path("navi_knightman_mace_overlay.animation")

-- not sure where to find this
local MACE_SFX = bn_assets.load_audio("dust_chute2.ogg")

local THUD_SFX = bn_assets.load_audio("golmhit_high.ogg")

---@param navi Entity
local function create_wrecking_ball_action(navi, hit_props)
  local action = Action.new(navi, "ROYAL_WRECKING_BALL")

  local spell = Spell.new(navi:team())
  spell:set_facing(navi:facing())
  spell:set_elevation(16)
  spell:set_hit_props(hit_props)

  spell:set_texture(MACE_TEXTURE)
  local spell_anim = spell:animation()
  spell_anim:load(MACE_ANIM_PATH)
  spell_anim:set_state("DEFAULT")

  local time = 0
  local max_spell_time = 22
  local radius_x = 40
  local radius_y = 24

  spell.on_update_func = function()
    local angle_vel = -math.pi * 2 / max_spell_time
    local angle = math.pi + angle_vel * time

    local offset_x = math.cos(angle) * radius_x
    local offset_y = math.sin(angle) * radius_y

    if spell:facing() == Direction.Left then
      offset_x = -offset_x
    end

    spell:set_movement_offset(offset_x, offset_y)

    -- resolve the tile to attack based on visual position
    local attack_direction = Direction.None

    if offset_x < -radius_x // 2 then
      attack_direction = Direction.Left
    elseif offset_x > radius_x // 2 then
      attack_direction = Direction.Right
    end

    if offset_y < -radius_y // 2 then
      attack_direction = Direction.join(attack_direction, Direction.Up)
    elseif offset_y > radius_y // 2 then
      attack_direction = Direction.join(attack_direction, Direction.Down)
    end

    local tile = spell:get_tile(attack_direction, 1)

    if tile then
      spell:attack_tile(tile)
      tile:set_highlight(Highlight.Solid)
    end

    -- update time and try to delete
    time = time + 1

    if time == max_spell_time then
      spell:delete()
    end
  end

  action.on_execute_func = function()
    Resources.play_audio(MACE_SFX)
    Field.spawn(spell, navi:current_tile())
  end

  action.on_action_end_func = function()
    spell:delete()
  end

  return action
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
  return ChipNaviLib.create_action(user, function(action, navi)
    -- decorate navi
    navi:set_texture(NAVI_TEXTURE)
    navi:set_palette(NAVI_PALETTE)
    navi:set_shadow(NAVI_SHADOW, NAVI_SHADOW_ANIM_PATH)
    navi:show_shadow(false)

    local navi_animation = navi:animation()
    navi_animation:load(NAVI_ANIM_PATH)

    local mace_overlay = navi:create_sync_node()
    local mace_overlay_sprite = mace_overlay:sprite()
    mace_overlay_sprite:set_texture(MACE_TEXTURE)
    mace_overlay_sprite:use_root_shader()
    mace_overlay:animation():load(MACE_OVERLAY_ANIM_PATH)

    -- hole panel check
    if not navi:current_tile():is_walkable() then
      return
    end

    -- add steps

    local vel_y = -8
    local peak_elevation = -vel_y * 32
    local elevation = peak_elevation

    navi:set_elevation(elevation)

    local init_step = action:create_step()
    init_step.on_update_func = function()
      init_step:complete_step()
      navi_animation:set_state("CHARACTER_MOVE", { { 4, 1 } })
      navi:show_shadow(true)
    end

    local fall_step = action:create_step()
    fall_step.on_update_func = function()
      elevation = elevation + vel_y

      navi:set_elevation(elevation)

      if elevation == 0 then
        fall_step:complete_step()

        Field.shake(4, 16)

        Resources.play_audio(THUD_SFX)

        navi_animation:set_state("CHARACTER_IDLE")
      end
    end

    ChipNaviLib.create_delay_step(action, 40)

    local attack_step = action:create_step()
    attack_step.on_update_func = function()
      -- we want the on_update_func for this step to run once
      -- other callbacks will handle updating + ending the step
      attack_step.on_update_func = nil

      local hit_props = HitProps.from_card(props, user:context())
      local navi_action = create_wrecking_ball_action(navi, hit_props)
      navi:queue_action(navi_action)

      navi_action:on_end(function()
        attack_step:complete_step()
        navi_animation:set_state("CHARACTER_IDLE")
      end)
    end

    -- delay before disappearing
    ChipNaviLib.create_delay_step(action, 30)

    local rise_init_step = action:create_step()
    rise_init_step.on_update_func = function()
      rise_init_step:complete_step()
      navi_animation:set_state("CHARACTER_MOVE", { { 4, 1 } })
    end

    local rise_step = action:create_step()
    rise_step.on_update_func = function()
      elevation = elevation - vel_y

      navi:set_elevation(elevation)

      if elevation == peak_elevation then
        rise_step:complete_step()
        navi:show_shadow(false)
      end
    end
  end)
end
