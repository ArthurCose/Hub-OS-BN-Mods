---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local APPEAR_SFX = bn_assets.load_audio("appear.ogg")

local MOVE_START_FRAMES = { { 1, 1 }, { 2, 1 }, { 3, 1 } }
local MOVE_END_FRAMES = { { 4, 1 }, { 3, 1 }, { 2, 1 }, { 1, 1 } }

---@class BattleNetwork6.Libraries.ChipNavi
local Lib = {}

---Reveals a navi then plays the CHARACTER_MOVE state
---@param navi Entity navi to hide
---@param callback fun() called as soon as the animation completes
function Lib.enter(navi, callback)
  if navi:deleted() then
    callback()
    return
  end

  navi:reveal()

  local animation = navi:animation()
  animation:set_state("CHARACTER_MOVE", MOVE_END_FRAMES)
  animation:on_complete(callback)
end

---Hides a navi after playing the CHARACTER_MOVE state
---@param navi Entity navi to hide
---@param callback fun() called after the animation completes
function Lib.exit(navi, callback)
  if navi:deleted() then
    callback()
    return
  end

  -- animate and hide navi_out
  local animation = navi:animation()
  animation:set_state("CHARACTER_MOVE", MOVE_START_FRAMES)
  animation:on_complete(function()
    navi:hide()
    callback()
  end)
end

---@param callback fun() called after the delay
function Lib.delay(duration, callback)
  local artifact = Artifact.new()
  Field.spawn(artifact, 0, 0)

  local time = duration

  local component = artifact:create_component(Lifetime.Scene)
  component.on_update_func = function()
    time = time - 1

    if time > 0 then
      return
    end

    artifact:delete()

    callback()
  end
end

---@param callback fun() called after the delay
function Lib.delay_for_swap(callback)
  Lib.delay(30, callback)
end

---Swaps a navi in using the CHARACTER_MOVE state on both navis
---@param navi_in Entity navi to reveal
---@param navi_out Entity navi to hide
---@param callback fun()
function Lib.swap_in(navi_in, navi_out, callback)
  -- make sure this character is hidden
  if not navi_in:deleted() then
    navi_in:hide()
  end

  Lib.exit(navi_out, function()
    Lib.delay_for_swap(function()
      Lib.enter(navi_in, callback)
    end)
  end)
end

---@param action Action
---@param navi Entity
function Lib.create_enter_step(action, navi)
  local step = action:create_step()
  step.on_update_func = function()
    step.on_update_func = nil
    Lib.enter(navi, function() step:complete_step() end)
  end
end

---@param action Action
---@param navi Entity
function Lib.create_appear_step(action, navi)
  local step = action:create_step()
  step.on_update_func = function()
    step.on_update_func = nil

    Lib.exit(action:owner(), function()
      Lib.delay(30, function()
        Resources.play_audio(APPEAR_SFX)

        Lib.enter(navi, function()
          step:complete_step()
        end)
      end)
    end)
  end
end

---Adds a delay step, calls on the first frame.
---@param action Action
---@param navi Entity
---@param delay number? 30 by default
function Lib.create_idle_step(action, navi, delay)
  delay = delay or 30

  local step = action:create_step()

  local function tick()
    delay = delay - 1
    if delay <= 0 then
      step:complete_step()
    end
  end

  step.on_update_func = function()
    if not navi:deleted() then
      navi:set_idle()
    end

    step.on_update_func = tick
    tick()
  end
end

---@param action Action
---@param delay number
function Lib.create_delay_step(action, delay)
  local step = action:create_step()
  step.on_update_func = function()
    delay = delay - 1
    if delay <= 0 then
      step:complete_step()
    end
  end
end

---@param action Action
---@param navi Entity
function Lib.create_exit_step(action, navi)
  local step = action:create_step()
  step.on_update_func = function()
    step.on_update_func = nil
    Lib.exit(navi, function() step:complete_step() end)
  end
end

---@param user Entity
---@param create_navi_steps fun(action: Action, navi: Entity)
function Lib.create_action(user, create_navi_steps)
  local action = Action.new(user)
  action:set_lockout(ActionLockout.new_sequence())

  action.on_execute_func = function()
    local previously_visible = user:sprite():visible()

    -- create navi
    local navi = Artifact.new(user:team())
    navi:set_facing(user:facing())
    navi:hide()

    Field.spawn(navi, user:current_tile())

    -- cleanup
    action:on_end(function()
      user:sprite():set_visible(previously_visible)
      navi:erase()
    end)

    -- appear
    Lib.create_appear_step(action, navi)

    -- build navi steps
    create_navi_steps(action, navi)

    -- exit
    Lib.create_exit_step(action, navi)
    Lib.create_enter_step(action, user)
  end

  return action
end

return Lib
