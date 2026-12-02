---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type SwordLib
local SwordLib = require("dev.konstinople.library.sword")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ palette = Resources.load_texture("battle_bn6_JT.palette.png") })
skins:add_skin({
  texture = Resources.load_texture("battle_bn5.grayscale.png"),
  palette = Resources.load_texture("battle_bn5.palette.png"),
  animation_path = _folder_path .. "battle_bn5.animation",
})

local TEXTURE = Resources.load_texture("battle_bn6.grayscale.png")
local PALETTE = Resources.load_texture("battle_bn6.palette.png")
local ANIM_PATH = "battle_bn6.animation"

local FIXED_CARD_ID = "BattleNetwork5.Class06.Fixed.001.Colonel"
local CHARGE_TIMING = { 100, 90, 80, 70, 60 }
local BLIND_DURATION = 3 * 60
local BLIND_COOLDOWN = BLIND_DURATION * 2

local DIVIDE_TEXTURE = bn_assets.load_texture("colonel_slashes.png")
local DIVIDE_ANIM_PATH = bn_assets.fetch_animation_path("colonel_slashes.animation")
local DIVIDE_SFX = bn_assets.load_audio("cross_slash.ogg")

local CAPE_SFX = bn_assets.load_audio("panelthrow.ogg")

local screen_divide = SwordLib.new_sword()

---@param player Entity
local function create_screen_divide_action(player)
  return screen_divide:create_action(player, function()
    Resources.play_audio(DIVIDE_SFX)

    local tile = player:current_tile()

    while tile do
      local has_hittable = false

      tile:find_entities(function(e)
        if e:hittable() and e:team() ~= player:team() then
          has_hittable = true
        end
        return false
      end)

      if has_hittable then
        break
      end

      local next_tile = tile:get_tile(player:facing(), 1)

      if not next_tile or next_tile:is_edge() then
        break
      end

      tile = next_tile
    end

    local spell = Spell.new(player:team())
    spell:set_facing(player:facing())
    spell:set_texture(DIVIDE_TEXTURE)

    local animation = spell:animation()
    animation:load(DIVIDE_ANIM_PATH)
    animation:set_state("SLASH_V")
    animation:on_complete(function()
      spell:delete()
    end)

    spell:set_hit_props(HitProps.new(
      70 + math.min(player:attack_level(), 5) * 10,
      Hit.Flinch | Hit.Flash,
      Element.Sword,
      player:context()
    ))

    spell.on_spawn_func = function()
      spell:attack_tile()
      spell:attack_tile(spell:get_tile(Direction.join(spell:facing_away(), Direction.Up), 1))
      spell:attack_tile(spell:get_tile(Direction.join(spell:facing_away(), Direction.Down), 1))
    end

    Field.spawn(spell, tile)
  end)
end

---@param player Entity
local function create_throw_cape_action(player)
  local action = Action.new(player, "CHARACTER_SWING_HAND_CAPELESS")
  action:set_lockout(ActionLockout.new_sequence())

  local step = action:create_step()

  action:on_anim_frame(2, function()
    Resources.play_audio(CAPE_SFX)

    local spell = Spell.new(player:team())
    spell:set_facing(player:facing())
    spell:set_texture(player:texture())
    spell:set_palette(player:palette())

    local spell_anim = spell:animation()
    spell_anim:copy_from(player:animation())
    spell_anim:set_state("THROWN_CAPE")
    spell_anim:on_complete(function()
      spell:delete()
    end)

    if player:facing() == Direction.Right then
      spell:set_offset(Tile:width() // 2, 0)
    else
      spell:set_offset(-Tile:width() // 2, 0)
    end

    spell:set_elevation(20)

    local hit_props = HitProps.new(
      0,
      Hit.Drain,
      Element.None
    )
    spell:set_hit_props(hit_props)

    spell.on_collision_func = function()
      spell:delete()
    end

    spell.on_attack_func = function(_, other)
      other:apply_status(Hit.Blind, BLIND_DURATION)
    end

    spell.on_update_func = function()
      spell:attack_tile()

      if not spell:is_moving() then
        spell:slide(spell:get_tile(spell:facing(), 1), 6)
      end
    end

    Field.spawn(spell, player:current_tile())

    step.on_update_func = function()
      if spell:deleted() then
        step:complete_step()
      end
    end
  end)

  return action
end

---@param player Entity
function player_init(player)
  player:set_height(47.0)
  player:set_texture(TEXTURE)
  player:set_palette(PALETTE)
  player:load_animation(ANIM_PATH)

  skins:apply_on_input(player, function(alternate_index)
    if alternate_index == 1 then
      player:set_name("Colonl\u{e001}")
    elseif alternate_index == 2 then
      player:set_height(62)
      player:set_charge_position(1, -32)
    end
  end)

  player.normal_attack_func = function(self)
    return Buster.new(self, false, player:attack_level())
  end

  player.calculate_charge_time_func = function()
    return CHARGE_TIMING[player:charge_level()] or CHARGE_TIMING[#CHARGE_TIMING]
  end

  player.charged_attack_func = function()
    return create_screen_divide_action(player)
  end

  -- cape
  local cape_cooldown = 0

  player:create_component(Lifetime.ActiveBattle).on_update_func = function()
    if cape_cooldown > 0 then
      cape_cooldown = cape_cooldown - 1
    end
  end

  player.special_attack_func = function()
    if cape_cooldown > 0 then
      local action = Action.new(player)
      action:set_lockout(ActionLockout.new_sequence())
      return action
    end

    cape_cooldown = BLIND_COOLDOWN
    return create_throw_cape_action(player)
  end

  -- fixed card
  local card = CardProperties.from_package(FIXED_CARD_ID, "C")
  player:set_fixed_card(card)

  -- intro
  player.intro_func = function()
    return Action.new(player, "INTRO")
  end

  -- emotions
  EmotionsLib.implement_supported_full(player)
end
