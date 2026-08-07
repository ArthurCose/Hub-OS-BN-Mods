---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.WindGust
local WindGustLib = require("BattleNetwork.WindGust")

local backward_gust_builder = WindGustLib.new_wind_gust()
backward_gust_builder:set_despawn_on_team_tile()

local ATTACK_SFX = bn_assets.load_audio("tengu_thrust.ogg")

local GUST_TEXTURE = bn_assets.load_texture("wind_puff.png")
local GUST_ANIMATION_PATH = bn_assets.fetch_animation_path("wind_puff.animation")
local WIND_SFX = bn_assets.load_audio("wind_burst.ogg")

local EXPLOSION_TEXTURE = bn_assets.load_texture("spell_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("spell_explosion.animation")
local EXPLOSION_SFX = bn_assets.load_audio("explosion_defeatedmob.ogg")

local FIXED_CARD_ID = "BattleNetwork6.Class06.Fixed.003.Falzar"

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
function player_init(player)
  player:set_height(70.0)
  player:load_animation("battle.animation")
  player:set_texture(Resources.load_texture("battle.png"))
  player:ignore_hole_tiles(true)
  player:boost_augment("BattleNetwork6.Program11.FloatShoes", 1)

  player:set_charge_position(2, -38)

  EmotionsLib.implement_supported_full(player)

  -- chip boost
  player:add_aux_prop(
    AuxProp.new()
    :require_card_time_freeze(false)
    :require_card_primary_element(Element.Wind)
    :increase_card_damage(10)
  )

  local special_cooldown = 0

  player.on_update_func = function()
    if special_cooldown > 0 then
      special_cooldown = special_cooldown - 1
    end
  end

  player.normal_attack_func = function(self)
    return Buster.new(self, false, player:attack_level())
  end

  local charge_timing = { 90, 80, 70, 65, 60 }
  player.calculate_charge_time_func = function()
    return charge_timing[player:charge_level()] or charge_timing[#charge_timing]
  end

  player.charged_attack_func = function()
    local action = Action.new(player, "TENGU_THRUST")

    action.on_execute_func = function()
      local hit_props = HitProps.new(
        40 + 10 * player:attack_level(),
        Hit.Flinch | Hit.Flash,
        Element.Wind,
        player:context()
      )

      for i = 1, 3 do
        local tile = player:get_tile(player:facing(), i)

        if tile then
          local spell = Hitbox.new(player:team())

          if i == 3 then
            hit_props.flags = Hit.Paralyze
          end

          spell:set_hit_props(hit_props)
          Field.spawn(spell, tile)
          Resources.play_audio(ATTACK_SFX)
        end
      end
    end

    return action
  end

  player.special_attack_func = function()
    if special_cooldown > 0 then
      local action = Action.new(player)
      action:set_lockout(ActionLockout.new_sequence())
      return action
    end

    special_cooldown = 60

    local action = Action.new(player, "CHARACTER_IDLE")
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

  -- fixed card
  local card = CardProperties.from_package(FIXED_CARD_ID, "T")
  player:set_fixed_card(card)
end
