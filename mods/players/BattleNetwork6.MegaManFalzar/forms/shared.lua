local bn_assets = require("BattleNetwork.Assets")
local beast_claw = require("./base_beast/beast_claw.lua")
local FormIntroLib = require("BattleNetwork.FormIntro")

local HIT_TEXTURE = bn_assets.load_texture("bn6_hit_effects.png")
local HIT_ANIMATION_PATH = bn_assets.fetch_animation_path("bn6_hit_effects.animation")

local Shared = {}

---@class _BattleNetwork6.FalzarMegaman.FormConfig
---@field base_animation_path string
---@field folder_path string
---@field element Element
---@field charge_timing number[]
---@field activate_callback fun()?
---@field deactivate_callback fun()?

---@param player Entity
---@param form PlayerForm
---@param config _BattleNetwork6.FalzarMegaman.FormConfig
function Shared.implement_form(player, form, config, beast_table)
  -- form assets
  local form_texture = Resources.load_texture(config.folder_path .. "battle.png")
  local form_animation_path = config.folder_path .. "battle.animation"
  local form_emotions_texture = Resources.load_texture(config.folder_path .. "emotions.png")
  local form_emotions_animation_path = config.folder_path .. "emotions.animation"

  -- resolve base assets to restore on deactivate
  -- however, base_beast assets will be applied instead if beastout is still active
  local base_element = player:element()
  local base_texture = player:texture()
  local base_animation_path = config.base_animation_path
  local base_emotions_texture = player:emotions_texture()
  local base_emotions_animation_path = player:emotions_animation_path()

  local base_beast_texture = Resources.load_texture("./base_beast/battle.png")
  local base_beast_animation_path = "./base_beast/battle.animation"
  local base_beast_emotions_texture = Resources.load_texture("./base_beast/emotions.png")
  local base_beast_emotions_animation_path = "./base_beast/emotions.animation"

  local decross_auxprop

  -- Intro animations for each form. Uses the FormIntro Library
  form.on_intro_func = function()
    if config.is_beast and not beast_table.beastout_active then
      FormIntroLib.animate_beast_out(player)
    else
      FormIntroLib.spawn_vibrating_form(player, form_texture, form_animation_path)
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
    beast_table.selected_form_name = config.name

    player:set_emotions_texture(form_emotions_texture)
    player:load_emotions_animation(form_emotions_animation_path)
    player:set_emotion("DEFAULT")
  end

  form.on_deselect_func = function()
    player:set_emotions_texture(prev_emotions_texture)
    player:load_emotions_animation(prev_emotions_animation_path)
    player:set_emotion(prev_emotion)

    -- For handling button behavior. Button is in base_beast.lua
    if config.name == "base_beast" then
      beast_table.button_pressed = false
      beast_table.button_anim:set_state("UNSELECTED")
    end
  end

  form.on_activate_func = function(self)
    player:set_element(config.element)
    player:set_texture(form_texture)
    player:load_animation(form_animation_path)

    -- handling data relevant to BeastOut
    beast_table.active_form_name = config.name -- Update string of "currently active" form
    beast_table.active_form = self             -- places current form to deactivate when BeastOut turns are up
    if config.is_beast then
      player:set_charge_with_shoot(false)      -- temp sim for feathershoot
      beast_table.beastout_active = true       -- for proper turn count behavior

      beast_table.button_pressed = true        -- prevents issue with button becoming selectable again
      beast_table.button_anim:set_state("SELECTED")
    end


    -- load emotions again in case we activated outside of card select
    player:set_emotions_texture(form_emotions_texture)
    player:load_emotions_animation(form_emotions_animation_path)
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

    if config.is_beast and not beast_table.props_enabled then
      player:add_aux_prop(beast_table.null_plus_30)
      player:boost_augment("HubOS.Augments.IgnoreHoles", 1)               -- AirShoes
      player:boost_augment("HubOS.Augments.IgnoreNegativeTileEffects", 1) -- FloatShoes
      beast_table.props_enabled = true
    end
  end

  form.on_deactivate_func = function()
    player:set_element(base_element)
    if decross_auxprop then player:remove_aux_prop(decross_auxprop) end -- minor optimization?
    if config.deactivate_callback then config.deactivate_callback() end

    if beast_table.beastout_active then
      player:set_texture(base_beast_texture)
      player:load_animation(base_beast_animation_path)
      player:set_emotions_texture(base_beast_emotions_texture)
      player:load_emotions_animation(base_beast_emotions_animation_path)

      beast_table.active_form = beast_table.base_beast_form
      beast_table.active_form_name = "base_beast"

      player.calculate_card_charge_time_func = function(self, card_properties)
        if not card_properties.time_freeze and card_properties.element == Element.None then
          return 40 -- only charge nondim null chips for FalzarClaw
        end
      end

      player.charged_card_func = function(self, card_properties)
        card_properties.damage = (player:attack_level() * 10) + 50
        return beast_claw(player, card_properties)
      end
    else -- i.e., if beastout_active is false
      player:set_texture(base_texture)
      player:load_animation(base_animation_path)
      player:set_emotions_texture(base_emotions_texture)
      player:load_emotions_animation(base_emotions_animation_path)
      beast_table.active_form = 0 -- back to init value
      beast_table.active_form_name = "base"

      if beast_table.props_enabled then
        player.calculate_card_charge_time_func = beast_table.base_card_charge_time
        player.charged_card_func = beast_table.base_card_charge
        player:set_charge_with_shoot(beast_table.charges_with_shoot)
        player:boost_augment("HubOS.Augments.IgnoreHoles", -1)
        player:boost_augment("HubOS.Augments.IgnoreNegativeTileEffects", -1)
        player:remove_aux_prop(beast_table.null_plus_30)
        beast_table.props_enabled = false
      end
    end
  end

  form.calculate_charge_time_func = function()
    return config.charge_timing[player:charge_level()] or config.charge_timing[#config.charge_timing]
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
