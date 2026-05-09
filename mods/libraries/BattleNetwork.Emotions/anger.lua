local shared = require("shared")

local EMOTION_NAME = "ANGER"
local BODY_COLOR = Color.new(160, 0, 0)
local DEFAULT_DURATION = 600

---@class AngerEmotion
---@field package color? Color
local Anger = {}
Anger.__index = Anger

---@param color Color
function Anger:set_color(color)
  self.color = color
end

---@param self AngerEmotion
---@param character Entity
local function handle_activated(self, character)
  local cleanup

  local remove_end_detection = shared.detect_end_once(character, EMOTION_NAME, function()
    cleanup()
  end)

  -- aux props
  local increase_damage_aux_prop = AuxProp.new()
      :require_card_damage(Compare.GT, 0)
      :increase_card_multiplier(1)
      :with_callback(function()
        if shared.get_emotion(character) == EMOTION_NAME then
          shared.set_emotion(character, "DEFAULT")
        end
        cleanup()
      end)

  character:add_aux_prop(increase_damage_aux_prop)

  local super_armor = AuxProp.new():declare_immunity(Hit.Flinch)
  character:add_aux_prop(super_armor)

  -- colors
  local character_sprite = character:sprite()

  local color_func = function()
    if shared.is_sprite_color_unmodified(character_sprite) then
      character_sprite:set_color(self.color or BODY_COLOR)
    end
  end

  local color_component = character:create_component(Lifetime.Scene)
  color_component.on_update_func = color_func
  color_func()

  -- timer
  local remaining_time = DEFAULT_DURATION
  local timer_component = character:create_component(Lifetime.Local)
  timer_component.on_update_func = function()
    remaining_time = remaining_time - 1

    if remaining_time <= 0 then
      shared.set_emotion(character, "DEFAULT")
      cleanup()
    end
  end

  cleanup = function()
    remove_end_detection()

    shared.detect_once(character, EMOTION_NAME, function()
      handle_activated(self, character)
    end)

    character:remove_aux_prop(increase_damage_aux_prop)
    character:remove_aux_prop(super_armor)
    color_component:eject()
    timer_component:eject()
  end
end

---Implements the ANGER emotion. Does not implement activation.
---@param character Entity
function Anger:implement(character)
  shared.detect_once(character, EMOTION_NAME, function()
    handle_activated(self, character)
  end)
end

---Adds AuxProps to apply the ANGER emotion
---@param character Entity
function Anger:implement_activation(character)
  character:add_aux_prop(AuxProp.new()
    :require_hit_damage(Compare.GT, 300)
    :with_callback(function()
      shared.set_emotion(character, EMOTION_NAME)
    end))

  -- stunlocked for 120f causes anger
  local flinch_remaining_time = 0
  ---@type Component?
  local timer_component

  local function create_timer()
    if timer_component or shared.get_emotion(character) == EMOTION_NAME then
      return
    end

    local function eject()
      if timer_component then
        timer_component:eject()
        timer_component = nil
        flinch_remaining_time = 0
      end
    end

    local time = 0

    timer_component = character:create_component(Lifetime.ActiveBattle)
    timer_component.on_update_func = function()
      if flinch_remaining_time <= 0 and character:remaining_status_time(Hit.Paralyze) <= 0 then
        eject()
        return
      end

      time = time + 1

      if flinch_remaining_time > 0 then
        flinch_remaining_time = flinch_remaining_time - 1
      end

      if time >= 120 then
        eject()
        shared.set_emotion(character, EMOTION_NAME)
      end
    end
  end

  character:register_status_callback(Hit.Flinch, function()
    flinch_remaining_time = 22 -- assuming we'll flinch for a full 22 frames
    create_timer()
  end)
  character:register_status_callback(Hit.Paralyze, create_timer)
end

return Anger
