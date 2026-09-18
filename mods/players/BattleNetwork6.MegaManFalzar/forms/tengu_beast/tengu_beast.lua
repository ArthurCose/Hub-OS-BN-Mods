---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
local shared = require("../shared")
local beast_claw = require("../base_beast/beast_claw.lua")
---@type BattleNetwork.WindGust
local WindGustLib = require("BattleNetwork.WindGust")

local forward_gust_builder = WindGustLib.new_wind_gust()
forward_gust_builder:set_sync_movements()

local backward_gust_builder = WindGustLib.new_wind_gust()
backward_gust_builder:set_despawn_on_team_tile()

local SLASH_TEXTURE = bn_assets.load_texture("wind_slash.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("wind_slash.animation")
local SLASH_SFX = bn_assets.load_audio("windrack.ogg")

local GUST_TEXTURE = bn_assets.load_texture("wind_puff.png")
local GUST_ANIMATION_PATH = bn_assets.fetch_animation_path("wind_puff.animation")
local WIND_SFX = bn_assets.load_audio("wind_burst.ogg")


local function create_back_gust(team, direction)
  local spell = backward_gust_builder:create_spell(team, direction)
  spell:set_facing(direction)
  spell:set_texture(GUST_TEXTURE)

  local animation = spell:animation()
  animation:load(GUST_ANIMATION_PATH)
  animation:set_state("GREEN")

  if direction == Direction.Right then
    spell:set_offset(-8, 0)
  else
    spell:set_offset(8, 0)
  end

  return spell
end


---@param player Entity
---@param form PlayerForm
---@param base_animation_path string
return function(player, form, base_animation_path, beast_table)
  shared.implement_form(player, form, {
      name = "tengu_beast",
      is_beast = true,
      folder_path = _folder_path,
      base_animation_path = base_animation_path,
      element = Element.Wind,
      charge_timing = { 100, 90, 80, 75, 70 }
    },
    beast_table)

  local special_cooldown = 0
  form.on_update_func = function()
    if special_cooldown > 0 then
      special_cooldown = special_cooldown - 1
    end
  end


  form.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  --form.charged_attack_func = function()
  --  return
  --end

  form.calculate_card_charge_time_func = function(self, card_properties)
    if not card_properties.time_freeze then -- only charge nondim chips
      return 40
    end
  end

  form.charged_card_func = function(self, card_properties)
    if card_properties.element == Element.None then -- can only charge null chips
      card_properties.damage = (player:attack_level() * 10) + 50
      return beast_claw(player, card_properties)
    end
    return Action.from_card(player, card_properties) -- to just use the chip normally owise
  end

  form.special_attack_func = function()
    if special_cooldown > 0 then
      local action = Action.new(player)
      action:set_lockout(ActionLockout.new_sequence())
      return action
    end

    special_cooldown = 60

    local action = Action.new(player, "PLAYER_IDLE")
    action:set_lockout(ActionLockout.new_sequence())

    local wait_step = action:create_step()
    local i = 0
    wait_step.on_update_func = function()
      i = i + 1
      if i == 10 then
        wait_step:complete_step()
      end
    end

    action.on_execute_func = function()
      Resources.play_audio(WIND_SFX)

      local team = player:team()
      local direction = player:facing_away()

      local x = 1
      if direction == Direction.Left then
        x = Field.width() - 2
      end
      for y = 1, Field.height() - 2 do
        Field.spawn(create_back_gust(team, direction), x, y)
      end
    end

    return action
  end
end
