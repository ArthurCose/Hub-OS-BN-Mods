local shared = require("shared")

local EMOTION_NAME = "EVIL"

---@class EvilEmotion
---@field package color? Color
local Evil = {}
Evil.__index = Evil

local already_evil = {}

---@param player Entity
local function force_evil(player)
  if already_evil[player:id()] then
    return
  end

  already_evil[player:id()] = true
  player:boost_augment("BattleNetwork.Evil", 1)

  local evil_func = function()
    -- force evil emotion
    player:set_emotion("EVIL")

    if player:emotion() ~= "EVIL" then
      player:set_emotion("DEFAULT")
    end
  end

  local color_component = player:create_component(Lifetime.Scene)
  color_component.on_update_func = evil_func
  evil_func()
end

---Implements the EVIL emotion. Does not implement activation.
---@param player Entity
function Evil:implement(player)
  shared.detect_once(player, EMOTION_NAME, function()
    force_evil(player)
  end)
end

---Adds AuxProps to apply the EVIL emotion
---@param player Entity
function Evil:implement_activation(player)
  player:add_aux_prop(AuxProp.new()
    :require_card_class(CardClass.Dark)
    :intercept_card(function(card_properties)
      force_evil(player)
      return card_properties
    end)
    :once()
  )
end

return Evil
