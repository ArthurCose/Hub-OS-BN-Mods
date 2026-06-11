---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local WHITE = Color.new(255, 255, 255)
local DEACTIVATE_SFX = bn_assets.load_audio("form_deactivate.ogg")

---@param create_soul fun(): Entity
---@param tile Tile
local function spawn_soul_visual(create_soul, tile)
  local soul = create_soul()
  local animation = soul:animation()
  animation:set_state("CHARACTER_IDLE")
  animation:set_playback(Playback.Loop)

  local x_multiplier = 1

  if soul:facing() == Direction.Left then
    x_multiplier = -1
  end

  -- slide to the right
  local MAX_SLIDE_TIME = 5
  local MAX_TIME = 16
  local SLIDE_PX_PER_FRAME = 8
  local time = 0

  local component = soul:create_component(Lifetime.ActiveBattle)
  component.on_update_func = function()
    time = time + 1

    if time >= MAX_TIME then
      component:eject()

      Resources.play_audio(DEACTIVATE_SFX)

      animation:set_state("CHARACTER_MOVE", { { 3, 2 } })
      animation:on_complete(function()
        soul:erase()
      end)

      return
    end

    if time > MAX_SLIDE_TIME then
      return
    end

    soul:set_offset(time * x_multiplier * SLIDE_PX_PER_FRAME, 0)
  end

  Field.spawn(soul, tile)
end

---@param user Entity
---@param create_soul fun(): Entity
return function(user, create_soul)
  user:cancel_actions()
  user:cancel_movement()

  -- modified flinch action
  local action = Action.new(user, "CHARACTER_HIT")
  action:set_lockout(ActionLockout.new_sequence())

  -- set the animation immediately
  user:animation():set_state("CHARACTER_HIT")

  local component = user:create_component(Lifetime.Scene)
  component.on_update_func = function()
    user:set_color(WHITE)
    user:sprite():set_color_mode(ColorMode.Add)
  end

  local i = 0

  local wait_step = action:create_step()
  wait_step.on_update_func = function()
    i = i + 1

    -- we want to flinch for 22 frames, confirmed by counting frames in battle
    if i == 21 then
      wait_step:complete_step()
    elseif i == 13 then
      spawn_soul_visual(create_soul, user:current_tile())
    end
  end

  user:queue_action(action)

  action.on_action_end_func = function()
    component:eject()
  end

  return action
end
