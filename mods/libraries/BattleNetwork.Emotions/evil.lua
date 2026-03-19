local shared = require("shared")

local EMOTION_NAME = "EVIL"
local BODY_COLOR = Color.new(200, 200, 200)

---@class EvilEmotion
---@field package color? Color
local Evil = {}
Evil.__index = Evil

---@param color Color
function Evil:set_color(color)
  self.color = color
end

---Implements the EVIL emotion. Does not implement activation.
---@param player Entity
function Evil:implement(player)
  shared.detect_once(player, EMOTION_NAME, function()
    local player_sprite = player:sprite()

    local color_func = function()
      -- force evil emotion
      player:set_emotion("EVIL")

      if shared.is_sprite_color_unmodified(player_sprite) then
        player_sprite:set_color_mode(ColorMode.Multiply)
        player_sprite:set_color(self.color or BODY_COLOR)
      end
    end

    local color_component = player:create_component(Lifetime.Scene)
    color_component.on_update_func = color_func
    color_func()
  end)
end

---Adds AuxProps to apply the EVIL emotion
---@param player Entity
function Evil:implement_activation(player)
  player:add_aux_prop(AuxProp.new()
    :require_card_class(CardClass.Dark)
    :intercept_card(function(card_properties)
      player:set_emotion("EVIL")
      return card_properties
    end)
  )
end

return Evil
