---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
local shared = require("shared")

local EMOTION_NAME = "EVIL"

---@class EvilEmotion
---@field package color? Color
local Evil = {}
Evil.__index = Evil

local already_evil = {}

local NPC_BODY_COLOR = Color.new(200, 200, 200)

---@param character Entity
local function apply_evil_to_npc(character)
  local character_sprite = character:sprite()

  local color_func = function()
    if shared.is_sprite_color_unmodified(character_sprite) then
      character_sprite:set_color_mode(ColorMode.Multiply)
      character_sprite:set_color(NPC_BODY_COLOR)
    end
  end

  local color_component = character:create_component(Lifetime.Scene)
  color_component.on_update_func = color_func
  color_func()

  -- blocked from using KARMA: GOOD chips
  character:add_aux_prop(AuxProp.new()
    :require_card_tag("KARMA: GOOD")
    :intercept_card(function()
      local elevation = character:height() + 8

      local poof = bn_assets.ParticlePoof.new("BIG_PURPLE")
      poof:set_elevation(elevation)
      Field.spawn(poof, character:current_tile())


      local rise_component = poof:create_component(Lifetime.Battle)
      rise_component.on_update_func = function()
        elevation = elevation + 1
        poof:set_elevation(elevation)
      end

      return nil
    end)
  )
end

---@param character Entity
local function force_evil(character)
  if already_evil[character:id()] then
    return
  end

  already_evil[character:id()] = true

  if Player.from(character) then
    -- only players support augments
    character:boost_augment("BattleNetwork.Evil", 1)
  else
    apply_evil_to_npc(character)
  end

  local evil_func = function()
    -- force evil emotion
    shared.set_emotion(character, EMOTION_NAME)

    if shared.get_emotion(character) ~= EMOTION_NAME then
      shared.set_emotion(character, "DEFAULT")
    end
  end

  local color_component = character:create_component(Lifetime.Scene)
  color_component.on_update_func = evil_func
  evil_func()
end

---Implements the EVIL emotion. Does not implement activation.
---@param character Entity
function Evil:implement(character)
  if shared.get_emotion(character) == EMOTION_NAME then
    -- prevent evil from retaining between battles
    shared.set_emotion(character, "DEFAULT")
  end

  shared.detect_once(character, EMOTION_NAME, function()
    force_evil(character)
  end)
end

---Adds AuxProps to apply the EVIL emotion
---@param character Entity
function Evil:implement_activation(character)
  character:add_aux_prop(AuxProp.new()
    :require_card_class(CardClass.Dark)
    :intercept_card(function(card_properties)
      force_evil(character)
      return card_properties
    end)
    :once()
  )
end

return Evil
