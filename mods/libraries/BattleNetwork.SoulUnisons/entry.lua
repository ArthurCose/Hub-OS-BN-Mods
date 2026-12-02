---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.SoulUnisons.SoulTimers
local SoulTimers = require("./soul_timer")

local UNITE_SFX = bn_assets.load_audio("flashbomb.ogg")

local BUTTON_TEXTURE = Resources.load_texture("button.png")
local BUTTON_ANIM_PATH = "button.animation"

local fade_sprite = Hud:create_node()
fade_sprite:set_texture(bn_assets.load_texture("pixel.png"))
fade_sprite:set_size(240, 160)
fade_sprite:set_layer(-50)
fade_sprite:hide()

local fade_color = Color.new(255, 255, 255, 0)

---@param owner Entity
local function resolve_unison_deck_card_index(owner)
  local items = owner:staged_items()

  local form_item = items[1]

  if not form_item or form_item.category == "form" then
    return
  end

  local last_item = items[#items]

  if last_item.category ~= "deck_card" then
    return
  end

  if last_item.index == 1 and owner:has_regular_card() then
    -- can't unison with a regged card
    return
  end

  return last_item.index
end

---@param owner Entity
---@param unisons BattleNetwork.SoulUnisons.SoulUnison[]
---@param deck_index number
local function resolve_unison(owner, unisons, deck_index)
  local emotion = owner:emotion()

  if emotion == "ANXIOUS" or emotion == "DARK" then
    return
  end

  if not deck_index then
    return
  end

  local card = owner:deck_card_properties(deck_index)

  if not card then
    return
  end

  for _, unison in ipairs(unisons) do
    if not unison._used and unison._test(card) then
      return unison
    end
  end
end

---@param self BattleNetwork.SoulUnisons.SoulUnisons
local function handle_selection(self)
  local player = self._owner
  local button_anim = self._button:animation()

  local deck_index = resolve_unison_deck_card_index(player)

  if deck_index and resolve_unison(player, self._unisons, deck_index) then
    button_anim:set_state("ENABLED")
  else
    button_anim:set_state("DISABLED")
  end
end


---@class BattleNetwork.SoulUnisons
local Lib = {}

---@class BattleNetwork.SoulUnisons.SoulUnison
---@field package _form PlayerForm
---@field package _test fun(card: CardProperties): boolean
---@field package _icon? string
---@field package _used? boolean

---@class BattleNetwork.SoulUnisons.SoulUnisons
---@field package _owner Entity
---@field package _button CardSelectButton
---@field package _unisons BattleNetwork.SoulUnisons.SoulUnison[]
local SoulUnisons = {}
SoulUnisons.__index = SoulUnisons

---@class BattleNetwork.SoulUnisons.SoulUnisonOptions
---@field icon? string
---@field test_card fun(card: CardProperties): boolean

---@param options BattleNetwork.SoulUnisons.SoulUnisonOptions
function SoulUnisons:create_form(options)
  local form = self._owner:create_hidden_form()

  self:register_form(form, options)

  return form
end

---@param form PlayerForm
---@param options BattleNetwork.SoulUnisons.SoulUnisonOptions
function SoulUnisons:register_form(form, options)
  self._unisons[#self._unisons + 1] = {
    _form = form,
    _test = options.test_card,
    _icon = options.icon,
  }
  handle_selection(self)
end

function SoulUnisons:button()
  return self._button
end

---@param player Entity
function Lib.new_timer(player)
  return SoulTimers.new(player)
end

---@param player Entity
function Lib.implement(player)
  local button = player:create_special_button()
  button:set_texture(BUTTON_TEXTURE)

  local button_anim = button:animation()
  button_anim:load(BUTTON_ANIM_PATH)
  button_anim:set_state("DISABLED")

  ---@type BattleNetwork.SoulUnisons.SoulUnison[]
  local unisons = {}

  button.use_func = function()
    -- resolve unison again, to reduce weird holes in our logic
    local deck_index = resolve_unison_deck_card_index(player)

    if not deck_index then
      return false
    end

    local unison = resolve_unison(player, unisons, deck_index)

    if not unison then
      return false
    end

    -- lock input for animating
    player:set_card_selection_blocked(true)

    -- animate
    local animate_artifact = Artifact.new()
    Field.spawn(animate_artifact, 0, 0)

    local animate_component = animate_artifact:create_component(Lifetime.Scene)
    local is_local = player:is_local()
    local time = 0
    animate_component.on_update_func = function()
      local DELAY = 4

      time = time + 1

      if time < DELAY then
        return
      end

      local progress = (time - 20) / 20

      -- apply at the midpoint
      if progress == 0.5 then
        if is_local then
          Resources.play_audio(UNITE_SFX)
        end

        unison._used = true

        player:stage_form(unison._form, unison._icon, function()
          unison._used = false

          -- stage the card again
          player:stage_deck_card(deck_index)
        end)

        -- stage discard, and fight to keep it staged until the form is popped
        local function stage_discard()
          player:stage_deck_discard(deck_index, function()
            player:pop_staged_item()

            if unison._used then
              stage_discard()
            end
          end)
        end

        stage_discard()
      end

      if is_local then
        fade_color.a = math.sin(math.pi * progress) * 255
        fade_sprite:set_color(fade_color)
        fade_sprite:reveal()
      end

      if progress < 1 then
        return
      end

      animate_artifact:delete()

      if is_local then
        fade_sprite:hide()
      end

      if not player:deleted() then
        player:set_card_selection_blocked(false)
      end
    end

    return true
  end

  ---@type BattleNetwork.SoulUnisons.SoulUnisons
  local o = {
    _owner = player,
    _button = button,
    _unisons = unisons,
  }
  setmetatable(o, SoulUnisons)

  button.on_selection_change_func = function()
    handle_selection(o)
  end

  return o
end

return Lib
