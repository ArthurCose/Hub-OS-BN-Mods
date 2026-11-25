local TEXTURE = Resources.load_texture("numbers.png")
local ANIM_PATH = "numbers.animation"

---@class BattleNetwork.SoulUnisons.SoulTimers
local Lib = {}

---@class BattleNetwork.SoulUnisons.SoulTimer
---@field package _owner Entity
---@field package _sprite Sprite
---@field package _animation Animation
---@field package _component Component?
---@field package _remaining_turns number
---@field package _base_turns number
---@field package _max_turns number
local SoulTimer = {}
SoulTimer.__index = SoulTimer

---@param owner Entity
function Lib.new(owner)
  local sprite = owner:emotion_node():create_node()
  sprite:set_texture(TEXTURE)
  sprite:set_color_mode(ColorMode.Multiply)
  sprite:set_color(Color.new(255, 255, 255))
  sprite:hide()

  local animation = Animation.new(ANIM_PATH)

  ---@type BattleNetwork.SoulUnisons.SoulTimer
  local o = {
    _owner = owner,
    _sprite = sprite,
    _animation = animation,
    _remaining_turns = 0,
    _base_turns = 3,
    _max_turns = math.huge,
  }

  setmetatable(o, SoulTimer)

  return o
end

---@param self BattleNetwork.SoulUnisons.SoulTimer
local function update_sprite(self)
  local clamped = math.max(0, math.min(9, self._remaining_turns))
  self._animation:set_state(tostring(clamped))
  self._animation:apply(self._sprite)
end

---@param owner Entity
local function resolve_boost(owner)
  local augment = owner:get_augment("BattleNetwork5.NaviCustomizer.Program35.SoulTime1")

  if not augment then
    return 0
  end

  return augment:level()
end

---@param callback fun()
function SoulTimer:start(callback)
  self._remaining_turns = math.min(
    self._max_turns,
    self._base_turns + resolve_boost(self._owner)
  )

  self._sprite:reveal()
  update_sprite(self)

  if self._component then
    return
  end

  self._component = self._owner:create_component(Lifetime.CardSelectOpen)
  self._component.on_update_func = function()
    self._remaining_turns = self._remaining_turns - 1
    update_sprite(self)

    if self._remaining_turns > 0 then
      return
    end

    callback()

    self._sprite:hide()
  end
end

---@param texture string
---@param animation_path string
function SoulTimer:set_resources(texture, animation_path)
  self._sprite:set_texture(texture)
  self._animation:load(animation_path)

  update_sprite(self)
end

---@param x number
---@param y number
function SoulTimer:set_offset(x, y)
  self._sprite:set_offset(x, y)
end

---@param color Color
function SoulTimer:set_color(color)
  self._sprite:set_color(color)
end

---@param turns number
function SoulTimer:set_base_turns(turns)
  self._base_turns = turns
end

---@param turns number
function SoulTimer:set_max_turns(turns)
  self._remaining_turns = math.min(turns, self._remaining_turns)
  self._max_turns = turns
end

function SoulTimer:cancel()
  if self._component then
    self._component:eject()
    self._component = nil
  end

  self._sprite:hide()
end

return Lib
