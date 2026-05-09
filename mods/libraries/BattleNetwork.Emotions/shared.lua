local shared = {}

---@class BattleNetwork.Emotions._NpcEmotionState
---@field emotion string
---@field listeners (fun(emotion: string): boolean)[]

---@type table<EntityId, BattleNetwork.Emotions._NpcEmotionState>
local npc_states = {}

---@param character Entity
---@param callback fun(state: BattleNetwork.Emotions._NpcEmotionState)
local function upsert_npc_state(character, callback)
  if character:deleted() then
    return
  end

  local id = character:id()
  local state = npc_states[id]

  if state then
    callback(state)
    return
  end

  state = {
    emotion = "DEFAULT",
    listeners = {}
  }

  npc_states[id] = state

  character:on_delete(function()
    npc_states[id] = nil
  end)

  callback(state)
end

---@param color Color
local function is_black(color)
  return color.r == 0 and color.g == 0 and color.b == 0 and color.a == 255
end

---@param sprite Sprite
function shared.is_sprite_color_unmodified(sprite)
  return sprite:color_mode() == ColorMode.Add and is_black(sprite:color())
end

---@param character Entity
---@param emotion string
---@param callback fun()
function shared.detect_once(character, emotion, callback)
  if Player.from(character) then
    if character:emotion() == emotion then
      callback()
    else
      local aux_prop = AuxProp.new():require_emotion(emotion):once():with_callback(callback)
      character:add_aux_prop(aux_prop)
    end

    return
  end

  upsert_npc_state(character, function(state)
    if state.emotion == emotion then
      callback()
      return
    end

    state.listeners[#state.listeners + 1] = function(new_emotion)
      if emotion == new_emotion then
        callback()
        return true
      end

      return false
    end
  end)
end

---@param character Entity
---@param emotion string
---@param callback fun()
function shared.detect_end_once(character, emotion, callback)
  local component = character:create_component(Lifetime.Scene)

  local ejected = false
  component.on_update_func = function()
    if shared.get_emotion(character) ~= emotion then
      component:eject()
      ejected = true
      callback()
    end
  end

  return function()
    if not ejected then
      component:eject()
    end
  end
end

---@param character Entity
---@param emotion string
function shared.set_emotion(character, emotion)
  if Player.from(character) then
    character:set_emotion(emotion)
    return
  end

  upsert_npc_state(character, function(state)
    state.emotion = emotion

    for i = #state.listeners, 1, -1 do
      local listener = state.listeners[i]
      local complete = listener(emotion)

      if complete then
        -- swap remove
        state.listeners[i] = state.listeners[#state.listeners]
        state.listeners[#state.listeners] = nil
      end
    end
  end)
end

---@param character Entity
function shared.get_emotion(character)
  if Player.from(character) then
    return character:emotion()
  end

  local state = npc_states[character:id()]

  if state then
    return state.emotion
  else
    return "DEFAULT"
  end
end

return shared
