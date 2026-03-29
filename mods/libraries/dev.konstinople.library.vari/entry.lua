local function contains(t, value)
  for k, v in ipairs(t) do
    if v == value then
      return true
    end
  end
  return false
end


---@class dev.konstinople.library.vari
local Lib = {}

---@class dev.konstinople.library.vari.Command
---@field name string
---@field sequence string[][]

---@class dev.konstinople.library.vari.CommandProcessor
---@field package _timeout? number
---@field package _hold_binding? fun(user: Entity): boolean
---@field package _binding fun(user: Entity): table<string, boolean>
local Processor = {}
Processor.__index = Processor

---All command processors timeout after 46 frames by default
---@param timeout number?
function Processor:set_timeout(timeout)
  self._timeout = timeout
end

---The default hold binding function looks like this:
---```lua
--- function(user)
---   return user:input_has(Input.Held.Use)
--- end
---```
---
---Switching from true to false during processing will end the step.
---A nil binding will allow the step to run until it times out.
---@param hold_binding? fun(user: Entity): boolean
function Processor:set_hold_binding(hold_binding)
  self._hold_binding = hold_binding
end

---The default binding function cancels opposing directional inputs, and
---prevents directional inputs from being detected when Shoot is pressed.
---
---The default implementation:
--- ```lua
--- function(user)
---   local b = user:input_has(Input.Held.Shoot)
---   local up = user:input_has(Input.Held.Up)
---   local down = user:input_has(Input.Held.Down)
---   local left = user:input_has(Input.Held.Left)
---   local right = user:input_has(Input.Held.Right)
---
---   return {
---     up = not b and up and not down,
---     down = not b and down and not up,
---     left = not b and left and not right,
---     right = not b and right and not left,
---     b = b
---   }
--- end
--- ```
---@param binding fun(user: Entity): table<string, boolean>
function Processor:set_binding(binding)
  self._binding = binding
end

---@param matching { current_step: number, command: dev.konstinople.library.vari.Command }[]
local function get_first_completed_recipe(matching)
  for _, match in ipairs(matching) do
    if match.current_step > #match.command.sequence then
      return match.command
    end
  end

  return nil
end

---@param user Entity
---@param commands dev.konstinople.library.vari.Command[]
---@param callback fun(command?: dev.konstinople.library.vari.Command)
function Processor:create_action(user, commands, callback)
  local action = Action.new(user)
  action:set_lockout(ActionLockout.new_sequence())

  self:add_step(action, commands, callback)

  return action
end

---@param action Action
---@param commands dev.konstinople.library.vari.Command[]
---@param callback fun(command?: dev.konstinople.library.vari.Command)
function Processor:add_step(action, commands, callback)
  local user = action:owner()

  ---@type { current_step: number, command: dev.konstinople.library.vari.Command }[]
  local matching = {}

  for i, command in ipairs(commands) do
    matching[i] = {
      current_step = 1,
      command = command
    }
  end

  local remaining_time = self._timeout or math.huge
  local held_use = false
  local prev_inputs = {}

  local step = action:create_step()
  step.on_update_func = function()
    remaining_time = remaining_time - 1

    local holding_use = false

    if self._hold_binding then
      holding_use = self._hold_binding(user)
    end

    held_use = held_use or holding_use

    if remaining_time < 0 or (held_use and not holding_use) or get_first_completed_recipe(matching) ~= nil or #matching == 0 then
      step:complete_step()

      callback(get_first_completed_recipe(matching))
      return
    end

    local drop_list = {}
    local inputs = self._binding(user)

    local function inputs_fail(required_inputs)
      -- has an input that should not be held
      for name, held in pairs(inputs) do
        if held and not contains(required_inputs, name) then
          return true
        end
      end
      return false
    end

    local function inputs_match(required_inputs)
      for _, name in ipairs(required_inputs) do
        -- checking prev_inputs avoids failing to match when players roll diagonals too quickly
        -- especially important when netplay pausing may cause missed inputs
        if not inputs[name] and not prev_inputs[name] then
          return false
        end
      end

      return true
    end

    for i, match in ipairs(matching) do
      local command = match.command

      local last_required_inputs = command.sequence[match.current_step - 1]
      local required_inputs = command.sequence[math.min(match.current_step, #command.sequence)]
      local fails_current_requirements = inputs_fail(required_inputs)

      if fails_current_requirements and (not last_required_inputs or inputs_fail(last_required_inputs)) then
        -- has an input that failed to match the current + previous requirements
        drop_list[#drop_list + 1] = i
      elseif not fails_current_requirements and match.current_step <= #command.sequence and inputs_match(required_inputs) then
        -- has all of the required inputs to continue
        match.current_step = match.current_step + 1
      end
    end

    for i = #drop_list, 1, -1 do
      table.remove(matching, drop_list[i])
    end

    prev_inputs = inputs
  end

  return step
end

---@return dev.konstinople.library.vari.CommandProcessor
function Lib.new_command_processor()
  local o = {
    _timeout = 46,
    _hold_binding = function(user)
      return user:input_has(Input.Held.Use)
    end,
    _binding = function(user)
      local b = user:input_has(Input.Held.Shoot)
      local up = user:input_has(Input.Held.Up)
      local down = user:input_has(Input.Held.Down)
      local left = user:input_has(Input.Held.Left)
      local right = user:input_has(Input.Held.Right)

      return {
        up = not b and up and not down,
        down = not b and down and not up,
        left = not b and left and not right,
        right = not b and right and not left,
        b = b
      }
    end
  }
  setmetatable(o, Processor)
  return o
end

return Lib
