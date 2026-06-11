---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local ACTIVATE_SFX = bn_assets.load_audio("form_activate.ogg")
local SHINE_TEXTURE = bn_assets.load_texture("shine.png")
local SHINE_ANIM_PATH = bn_assets.fetch_animation_path("shine.animation")
local SHINE_SFX = bn_assets.load_audio("shine.ogg")
local PIXEL_TEXTURE = bn_assets.load_texture("pixel.png")

---@param bot Entity
local function spawn_shine(bot)
  local artifact = Artifact.new()
  artifact:set_texture(SHINE_TEXTURE)
  artifact:set_facing(bot:facing())
  artifact:set_offset(0, -bot:height() // 2)

  artifact:set_layer(-5)

  local animation = artifact:animation()
  animation:load(SHINE_ANIM_PATH)
  animation:set_state("DEFAULT")
  animation:on_complete(function()
    artifact:delete()
  end)

  Field.spawn(artifact, bot:current_tile())
end

local function inverse_lerp(a, b, value)
  return (value - a) / (b - a)
end

---@param soul Entity
return function(soul)
  local action = Action.new(soul)
  action:set_lockout(ActionLockout.new_sequence())

  local action_props = action:copy_card_properties()
  action_props.time_freeze = true
  action_props.skip_time_freeze_intro = true
  action:set_card_properties(action_props)

  -- spawn fade and display shine
  local fade_entity
  local fade_color = Color.new(0, 0, 0, 0)

  action.on_execute_func = function()
    -- spawn fade
    fade_entity = Artifact.new()
    fade_entity:set_texture(PIXEL_TEXTURE)
    local fade_sprite = fade_entity:sprite()
    fade_sprite:set_size(
      Field.width() * Tile:width(),
      Field.height() * Tile:height() * 2
    )
    fade_entity:set_offset(0, -Field.height() * Tile:height())
    fade_entity:create_component(Lifetime.Scene).on_update_func = function()
      fade_sprite:set_color(fade_color)
      fade_sprite:set_color_mode(ColorMode.Multiply)
    end
    Field.spawn(fade_entity, 0, 0)

    -- display shine
    Resources.play_audio(SHINE_SFX)
    spawn_shine(soul)

    -- start hidden
    soul:hide()
    soul:set_layer(-5)
  end

  -- darken then reveal
  local MAX_DARKEN_TIME = 16

  local darken_time = 0
  local darken_step = action:create_step()
  darken_step.on_update_func = function()
    if darken_time >= MAX_DARKEN_TIME then
      darken_step:complete_step()
      soul:reveal()
      return
    end

    darken_time = darken_time + 1
    fade_color.a = darken_time / MAX_DARKEN_TIME * 255
  end

  -- slide to the right
  local MAX_SLIDE_TIME = 20
  local SLIDE_PX_PER_FRAME = 2
  local x_multiplier = 1

  if soul:facing() == Direction.Left then
    x_multiplier = -1
  end

  local slide_time = 0
  local slide_step = action:create_step()
  slide_step.on_update_func = function()
    if slide_time >= MAX_SLIDE_TIME then
      slide_step:complete_step()
      return
    end

    slide_time = slide_time + 1
    soul:set_offset(slide_time * x_multiplier * SLIDE_PX_PER_FRAME, 0)
  end

  -- hold position
  local hold_time = 0
  local hold_step = action:create_step()
  hold_step.on_update_func = function()
    if hold_time >= 30 then
      hold_step:complete_step()
      Resources.play_audio(ACTIVATE_SFX)
      spawn_shine(soul)
      return
    end

    hold_time = hold_time + 1
  end

  -- spin
  local MAX_SPIN_TIME = 20

  local spin_time = 0
  local spin_step = action:create_step()
  spin_step.on_update_func = function()
    if spin_time >= MAX_SPIN_TIME then
      spin_step:complete_step()
      soul:set_offset(0, 0)
      return
    end

    spin_time = spin_time + 1

    local progress = spin_time / MAX_SPIN_TIME
    local angle = math.pi * 2 * .8 * spin_time
    local dist = SLIDE_PX_PER_FRAME * MAX_SLIDE_TIME * (1 - progress)

    soul:set_offset(
      math.cos(angle) * dist * x_multiplier,
      math.sin(angle) * dist
    )

    fade_color.a =
        math.min(
          1,
          inverse_lerp(MAX_SPIN_TIME, MAX_SPIN_TIME - 8, spin_time)
        ) * 255
  end

  -- cleanup
  action.on_action_end_func = function()
    soul:set_layer(0)

    if fade_entity then
      fade_entity:delete()
    end
  end

  soul:queue_action(action)

  return action
end
