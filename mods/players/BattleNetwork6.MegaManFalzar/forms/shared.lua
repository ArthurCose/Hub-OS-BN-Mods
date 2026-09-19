local bn_assets = require("BattleNetwork.Assets")
local BaseBeast = require("base_beast/base_beast.lua")
local FormIntroLib = require("BattleNetwork.FormIntro")

local HIT_TEXTURE = bn_assets.load_texture("bn6_hit_effects.png")
local HIT_ANIMATION_PATH = bn_assets.fetch_animation_path("bn6_hit_effects.animation")

local BASE_BEAST_TEXTURE = Resources.load_texture("base_beast/battle.png")
local BASE_BEAST_ANIM_PATH = _folder_path .. "base_beast/battle.animation"
local BASE_BEAST_EMOTIONS_TEXTURE = Resources.load_texture("base_beast/emotions.png")
local BASE_BEAST_EMOTIONS_ANIM_PATH = _folder_path .. "base_beast/emotions.animation"
local BEAST_OVER_EMOTIONS_ANIM_PATH = _folder_path .. "base_beast/emotions_beast_over.animation"

local Shared = {}

---@class _BattleNetwork6.MegaManFalzar.SharedState
---@field base_animation_path string
---@field beastouts_remaining number
---@field beastout_active boolean
---@field beastout_cleanup fun()?
---@field emotion_override string?
---@field base_beast_form PlayerForm?
---@field beast_over_form PlayerForm?
---@field beast_out_map table<PlayerForm, PlayerForm> Base form -> Beast out form
---@field beast_in_map table<PlayerForm, PlayerForm> Beast out form -> Base form
---@field base_forms PlayerForm[]
---@field selected_form PlayerForm? Form being selected/staged in CustScreen before activation
---@field active_form PlayerForm? Form in use for deactivating / activating beast out


---@type table<EntityId, _BattleNetwork6.MegaManFalzar.SharedState>
local shared_states = {}

---@param player Entity
function Shared.build_state(player, base_animation_path)
  ---@type _BattleNetwork6.MegaManFalzar.SharedState
  local state = {
    base_animation_path = base_animation_path,
    beastouts_remaining = 0,
    beastout_active = false,
    beast_out_map = {},
    beast_in_map = {},
    base_forms = {},
    props_enabled = false,
    button_pressed = false,
    button_anim = 0,
  }
  shared_states[player:id()] = state

  -- handle emotions
  local component = player:create_component(Lifetime.Scene)

  component.on_update_func = function()
    if player:get_augment("BattleNetwork.Evil") then
      component:eject()

      -- remove form options
      for _, base_form in ipairs(state.base_forms) do
        base_form:deactivate()
      end

      -- cancel current form
      if state.active_form then
        state.active_form:deactivate()
      end

      return
    end

    if state.emotion_override then
      player:set_emotion(state.emotion_override)
    end
  end

  return state
end

---@param player Entity
function Shared.get_state(player)
  return shared_states[player:id()]
end

---@param player Entity
---@param form_map [PlayerForm, PlayerForm][] Base Form -> Beast Form
function Shared.build_beast_out_map(player, form_map)
  local state = Shared.get_state(player)

  for _, tuple in ipairs(form_map) do
    local base_form, beast_form = table.unpack(tuple)

    state.beast_out_map[base_form] = beast_form
    state.beast_out_map[beast_form] = base_form
    state.base_forms[#state.base_forms + 1] = base_form
  end
end

---@class _BattleNetwork6.FalzarMegaman.FormConfig
---@field is_beast boolean?
---@field folder_path string
---@field emotions_folder_path string?
---@field intro_sfx string?
---@field element Element
---@field charge_timing number[]
---@field activate_callback fun()?
---@field deactivate_callback fun()?

---@param player Entity
---@param form PlayerForm
---@param config _BattleNetwork6.FalzarMegaman.FormConfig
function Shared.implement_form(player, form, config)
  local shared_state = Shared.get_state(player)

  -- form assets
  local form_texture = Resources.load_texture(config.folder_path .. "battle.png")
  local form_animation_path = config.folder_path .. "battle.animation"
  local emotions_folder_path = config.emotions_folder_path or config.folder_path
  local form_emotions_texture = Resources.load_texture(emotions_folder_path .. "emotions.png")
  local form_emotions_animation_path = emotions_folder_path .. "emotions.animation"

  -- resolve base assets to restore on deactivate
  -- however, base_beast assets will be applied instead if beastout is still active
  local base_element = player:element()
  local base_texture = player:texture()
  local base_animation_path = shared_state.base_animation_path
  local base_emotions_texture = player:emotions_texture()
  local base_emotions_animation_path = player:emotions_animation_path()

  local decross_auxprop

  -- Intro animations for each form. Uses the FormIntro Library
  form.on_intro_func = function()
    if config.is_beast and not shared_state.beastout_active then
      FormIntroLib.animate_beast_out(player)
    else
      FormIntroLib.spawn_vibrating_form(player, form_texture, form_animation_path)
    end

    if config.intro_sfx then
      Resources.play_audio(config.intro_sfx)
    end
  end -- Trying to mimc the animations of BN6 as closely as I can

  -- storage for restoring emotions on deselect
  local prev_emotion
  local prev_emotions_texture
  local prev_emotions_animation_path

  form.on_select_func = function()
    prev_emotion = player:emotion()
    prev_emotions_texture = player:emotions_texture()
    prev_emotions_animation_path = player:emotions_animation_path()
    shared_state.selected_form = form

    player:set_emotions_texture(form_emotions_texture)

    if form == shared_state.beast_over_form then
      player:load_emotions_animation(BEAST_OVER_EMOTIONS_ANIM_PATH)
    else
      player:load_emotions_animation(form_emotions_animation_path)
    end

    player:set_emotion("DEFAULT")
  end

  form.on_deselect_func = function()
    shared_state.selected_form = nil

    player:set_emotions_texture(prev_emotions_texture)
    player:load_emotions_animation(prev_emotions_animation_path)
    player:set_emotion(prev_emotion)
  end

  form.on_activate_func = function(self)
    player:set_element(config.element)
    player:set_texture(form_texture)
    player:load_animation(form_animation_path)

    -- handling data relevant to BeastOut
    shared_state.active_form = self -- places current form to deactivate when BeastOut turns are up

    -- load emotions again in case we activated outside of card select
    player:set_emotions_texture(form_emotions_texture)

    if form == shared_state.beast_over_form then
      player:load_emotions_animation(BEAST_OVER_EMOTIONS_ANIM_PATH)
    else
      player:load_emotions_animation(form_emotions_animation_path)
    end

    player:set_emotion("DEFAULT")

    -- handle decross (only if the form has an element other than None, minor optimization?)
    if config.element ~= Element.None then
      decross_auxprop = AuxProp.new()
          :require_hit_element_is_weakness()
          :require_hit_damage(Compare.GT, 0)
          :with_callback(function()
            form:deactivate()
            player:apply_status(Hit.Flinch, 1)

            -- cancel movement and actions even if super armor is active
            player:cancel_movement()
            player:cancel_actions()
          end)
          :once()
      player:add_aux_prop(decross_auxprop)
    end

    if config.activate_callback then config.activate_callback() end

    if config.is_beast and not shared_state.beastout_active then
      shared_state.beastout_active = true
      shared_state.beastout_cleanup = BaseBeast.override(player)
      shared_state.beastouts_remaining = shared_state.beastouts_remaining - 1
    end
  end

  form.on_deactivate_func = function()
    player:set_element(base_element)
    if decross_auxprop then player:remove_aux_prop(decross_auxprop) end -- minor optimization?
    if config.deactivate_callback then config.deactivate_callback() end

    if shared_state.beastout_active then
      player:set_texture(BASE_BEAST_TEXTURE)
      player:load_animation(BASE_BEAST_ANIM_PATH)
      player:set_emotions_texture(BASE_BEAST_EMOTIONS_TEXTURE)
      player:load_emotions_animation(BASE_BEAST_EMOTIONS_ANIM_PATH)

      shared_state.active_form = shared_state.base_beast_form
    else -- i.e., if beastout_active is false
      player:set_texture(base_texture)
      player:load_animation(base_animation_path)
      player:set_emotions_texture(base_emotions_texture)
      player:load_emotions_animation(base_emotions_animation_path)
      shared_state.active_form = nil

      Shared.cancel_beast_out(player)
    end
  end

  form.calculate_charge_time_func = function()
    return config.charge_timing[player:charge_level()] or config.charge_timing[#config.charge_timing]
  end
end

---@param player Entity
function Shared.cancel_beast_out(player)
  local shared_state = Shared.get_state(player)

  if not shared_state.beastout_active then
    return
  end

  shared_state.beastout_active = false

  if shared_state.beastout_cleanup then
    shared_state.beastout_cleanup()
    shared_state.beastout_cleanup = nil
  end

  if not shared_state.emotion_override then
    shared_state.emotion_override = "TIRED"
  elseif shared_state.emotion_override == "TIRED" then
    shared_state.emotion_override = "EXHAUSTED"

    for _, base_form in ipairs(shared_state.base_forms) do
      base_form:deactivate()
    end
  end
end

---@param character Entity
---@param state string
---@param offset_x number
---@param offset_y number
function Shared.spawn_hit_artifact(character, state, offset_x, offset_y)
  local artifact = Artifact.new()
  artifact:set_facing(Direction.Right)
  artifact:set_never_flip()
  artifact:set_texture(HIT_TEXTURE)

  artifact:load_animation(HIT_ANIMATION_PATH)
  local anim = artifact:animation()
  anim:set_state(state)
  anim:apply(artifact:sprite())

  anim:on_complete(function()
    artifact:erase()
  end)

  local movement_offset = character:movement_offset()
  artifact:set_offset(
    movement_offset.x + offset_x,
    movement_offset.y + offset_y
  )

  Field.spawn(artifact, character:current_tile())
end

return Shared
