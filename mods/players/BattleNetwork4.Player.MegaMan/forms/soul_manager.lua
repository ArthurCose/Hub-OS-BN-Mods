---@type BattleNetwork.SoulUnisons
local SoulUnisons = require("BattleNetwork.SoulUnisons")
---@type BattleNetwork.FormIntro
local FormIntro = require("BattleNetwork.FormIntro")

local BUTTON_PREVIEW_TEXTURE = Resources.load_texture("../soul_unison_preview.png")
local BUTTON_TEXTURE = Resources.load_texture("../button.png")
local BUTTON_ANIM_PATH = _folder_path .. "../button.animation"

local cached_animations = {}

---@param player Entity
local function create_overlay_component(player, texture, animation_path)
  local overlay_animation = cached_animations[animation_path]

  if not overlay_animation then
    overlay_animation = Animation.new(animation_path)
    cached_animations[animation_path] = overlay_animation
  end

  local overlay = player:create_node()
  overlay:set_texture(texture)
  overlay:use_root_shader(true)

  local time = 0
  local function apply()
    overlay:reveal()

    local player_state = player:animation():state()
    local overlay_state = player_state

    if not overlay_animation:has_state(overlay_state) then
      local at_index = player_state:find("@", nil, true)

      if at_index then
        overlay_state = player_state:sub(1, at_index - 1)
      end
    end

    if not overlay_animation:has_state(overlay_state) then
      overlay:hide()
      return
    end

    if overlay_animation:state() ~= overlay_state then
      time = 0
    end

    overlay_animation:set_state(overlay_state)
    overlay_animation:set_playback(Playback.Loop)
    overlay_animation:sync_time(time)
    overlay_animation:apply(overlay)

    time = time + 1
  end

  apply()

  local overlay_component = player:create_component(Lifetime.Local)
  overlay_component.on_update_func = apply

  return function()
    overlay_component:eject()
    player:remove_node(overlay)
  end
end

---@class BattleNetwork4.Player.MegaMan._SoulManager
---@field package _owner Entity
---@field package _unisons BattleNetwork.SoulUnisons.SoulUnisons
---@field package _soul_timer BattleNetwork.SoulUnisons.SoulTimer
---@field package _evil? boolean
---@field package _active_form? PlayerForm
local SoulManager = {}
SoulManager.__index = SoulManager

function SoulManager:owner()
  return self._owner
end

---@class BattleNetwork4.Player.MegaMan._SoulOptions
---@field folder_path string
---@field element Element
---@field required_element Element
---@field require_recover? boolean
---@field require_hit_flag? Hit
---@field overlay_texture? string
---@field overlay_anim_path? string
---@field on_activate_func? fun(form: PlayerForm): fun()?
---@field on_deactivate_func? fun()
---@field normal_attack_func? fun(): Action?
---@field calculate_charge_time_func? fun(form: PlayerForm, card: CardProperties): number
---@field charged_attack_func? fun(): Action?
---@field special_attack_func? fun(): Action?
---@field charged_card_func? fun(form: PlayerForm, card: CardProperties): Action?
---@field calculate_card_charge_time_func? fun(form: PlayerForm, card: CardProperties): number?

---@param options BattleNetwork4.Player.MegaMan._SoulOptions
function SoulManager:create_form(options)
  local player = self._owner
  local form = player:create_hidden_form()

  -- register unison
  self._unisons:register_form(form, {
    icon = options.folder_path .. "/icon.png",
    test_card = function(card)
      -- Obey Recovery rules for Roll Soul
      if options.require_recover and card.recover <= 0 then
        return false
      end

      -- Obey Hit Flag rules for Guts Soul
      if options.require_hit_flag and card.hit_flags & options.require_hit_flag == 0 then
        return false
      end

      -- Dark chip without Chaos Unison
      if card.card_class == CardClass.Dark then
        return false
      end

      return options.required_element == card.element
    end
  })

  form.on_intro_func = function()
    -- FormIntro.spawn_spinning_form(
    --   player,
    --   options.folder_path .. "/battle.png",
    --   options.folder_path .. "/battle.animation"
    -- )
  end

  local previous_element = Element.None
  local delete_overlay
  local activate_cleanup
  form.on_activate_func = function()
    previous_element = player:element()

    if options.overlay_texture and options.overlay_anim_path then
      delete_overlay = create_overlay_component(
        player,
        options.folder_path .. options.overlay_texture,
        options.folder_path .. options.overlay_anim_path
      )
    end

    player:set_element(options.element)
    player:set_texture(options.folder_path .. "/battle.png")
    player:load_animation(options.folder_path .. "/battle.animation")
    player:set_emotions_texture(options.folder_path .. "/emotions.png")
    player:load_emotions_animation(_folder_path .. "emotions.animation")
    player:set_emotion("DEFAULT")

    player:remember("KARMA_VALUE", 128)
    player:remember("PAUSE_KARMA_GAIN", 0)
    player:remember("PAUSE_KARMA_LOSS", 0)
    player:remember("DISABLE_DARK_CHIP_SLOTS", 0)

    self._soul_timer:start(function()
      form:deactivate()
    end)
    self._active_form = form

    if options.on_activate_func then
      activate_cleanup = options.on_activate_func(form)
    end
  end

  form.on_deactivate_func = function()
    player:set_element(previous_element)

    if delete_overlay then
      delete_overlay()
    end

    player:set_emotions_texture(_folder_path .. "../emotions.png")
    player:load_emotions_animation(_folder_path .. "../emotions.animation")
    player:set_texture(_folder_path .. "../battle.png")
    player:load_animation(_folder_path .. "../battle.animation")

    if self._evil then
      player:set_emotion("EVIL")

      player:remember("KARMA_VALUE", 0)
      player:remember("PAUSE_KARMA_GAIN", 0)
      player:remember("PAUSE_KARMA_LOSS", 0)
      player:remember("DISABLE_DARK_CHIP_SLOTS", 0)
    else
      player:remember("KARMA_VALUE", 128)
    end

    self._soul_timer:cancel()
    self._active_form = nil

    if options.on_deactivate_func then
      options.on_deactivate_func()
    end

    if activate_cleanup then
      activate_cleanup()
    end
  end

  form.normal_attack_func = options.normal_attack_func
  form.calculate_charge_time_func = options.calculate_charge_time_func
  form.charged_attack_func = options.charged_attack_func
  form.special_attack_func = options.special_attack_func
  form.calculate_card_charge_time_func = options.calculate_card_charge_time_func
  form.charged_card_func = options.charged_card_func
end

---@param player Entity
return function(player)
  local unisons = SoulUnisons.implement(player)

  local button = unisons:button()

  -- supplying button textures isn't really necessary,
  -- but we want to avoid future changes to the default art in the library to stay faithful to BN4
  -- (BN5 has a different unison button, may make sense to switch eventually)
  button:set_texture(BUTTON_TEXTURE)
  button:animation():load(BUTTON_ANIM_PATH)
  button:set_preview_texture(BUTTON_PREVIEW_TEXTURE)

  local soul_timer = SoulUnisons.new_timer(player)
  soul_timer:set_offset(34, 3)

  ---@type BattleNetwork4.Player.MegaMan._SoulManager
  local o = {
    _owner = player,
    _unisons = unisons,
    _soul_timer = soul_timer
  }

  -- handle dark chips
  local evil_aux = AuxProp.new()
      :require_action(ActionType.Card)
      :require_card_class(CardClass.Dark)
      :intercept_action(function(action)
        o._evil = true
        o._active_form:deactivate()
        return action
      end)
      :once()
  player:add_aux_prop(evil_aux)

  setmetatable(o, SoulManager)

  return o
end
