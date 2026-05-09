local shared = require("shared")

---@class BattleNetwork.Emotions
local Lib = {}

---@return SynchroEmotion
function Lib.new_synchro()
  local synchro = {}
  setmetatable(synchro, require("synchro.lua"))
  return synchro
end

---@return AngerEmotion
function Lib.new_anger()
  local anger = {}
  setmetatable(anger, require("anger.lua"))
  return anger
end

---@return EvilEmotion
function Lib.new_evil()
  local anger = {}
  setmetatable(anger, require("evil.lua"))
  return anger
end

---Implements supported emotions
---@param character Entity
function Lib.implement_supported(character)
  local synchro = Lib.new_synchro()
  synchro:implement(character)

  local anger = Lib.new_anger()
  anger:implement(character)

  local evil = Lib.new_evil()
  evil:implement(character)
end

---Implements supported emotions and sets listeners for activation
---
---This will overwrite living.on_counter_func
---@param character Entity
function Lib.implement_supported_full(character)
  local synchro = Lib.new_synchro()
  synchro:implement(character)
  synchro:implement_activation(character)

  local anger = Lib.new_anger()
  anger:implement(character)
  anger:implement_activation(character)

  local evil = Lib.new_evil()
  evil:implement(character)
  evil:implement_activation(character)

  return {
    synchro = synchro,
    anger = anger,
    evil = evil,
  }
end

---Allows emotions to be read on non player characters
---@param character Entity
function Lib.get_emotion(character)
  return shared.get_emotion(character)
end

---Allows emotions to be set on non player characters
---@param character Entity
---@param emotion string
function Lib.set_emotion(character, emotion)
  return shared.set_emotion(character, emotion)
end

return Lib
