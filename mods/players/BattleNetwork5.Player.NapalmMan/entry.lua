---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local FIXED_CARD_ID = "BattleNetwork5.Class06.Fixed.004.ProtoMan.NapalmBomb"

-- may merge this into the normal vulcan_impact
local VULCAN_IMPACT_TEXTURE = Resources.load_texture("vulcan_impact.png")
local VULCAN_IMPACT_ANIM_PATH = "vulcan_impact.animation"

local FLARE_TEXTURE = bn_assets.load_texture("buster_flare.png")
local FLARE_ANIM_PATH = bn_assets.fetch_animation_path("buster_flare.animation")

local SFX = bn_assets.load_audio("vulcan.ogg")

---@param player Entity
local function is_holding_direction(player)
  return
      player:input_has(Input.Held.Up) or
      player:input_has(Input.Held.Down) or
      player:input_has(Input.Held.Left) or
      player:input_has(Input.Held.Right)
end

---@param team Team
---@param direction Direction
---@param tile Tile
---@param hit_props HitProps
local function spawn_vulcan_attack(team, direction, tile, hit_props)
  local hit_tiles = { tile }

  if not tile:is_edge() then
    hit_tiles[2] = tile:get_tile(direction, 1)
  end

  for _, new_tile in ipairs(hit_tiles) do
    local spell = Spell.new(team)
    spell:set_hit_props(hit_props)
    spell.on_update_func = function(spell)
      spell:attack_tile()
      spell:delete()
    end
    spell.on_attack_func = function(_, other)
      local hit_artifact = bn_assets.HitParticle.new("PEASHOT")
      hit_artifact:set_offset(
        math.random(-24, 24),
        math.random(-32, -16)
      )
      Field.spawn(hit_artifact, spell:current_tile())
    end

    Field.spawn(spell, new_tile)
  end
end

---@param user Entity
local function find_hittable_tile_ahead(user)
  local facing = user:facing()
  local tile = user:get_tile(facing, 1)

  local found_hittable = false

  ---@param e Entity
  local hittable_test = function(e)
    if not e:is_team(user) and e:hittable() and not e:intangible() then
      found_hittable = true
    end
    return false
  end

  while tile do
    tile:find_characters(hittable_test)

    if found_hittable then
      return tile
    end

    tile:find_obstacles(hittable_test)

    if found_hittable then
      return tile
    end

    tile = tile:get_tile(facing, 1)
  end
end

---@param player Entity
local function queue_napalm_vulcan(player)
  local action = Action.new(player)
  action:set_lockout(ActionLockout.new_sequence())

  local step = action:create_step()

  action.on_execute_func = function()
    -- build flare attachment
    local flare = action:create_attachment("ENDPOINT")
    local flare_sprite = flare:sprite()
    flare_sprite:set_texture(FLARE_TEXTURE)
    flare_sprite:hide()

    local flare_animation = flare:animation()
    flare_animation:load(FLARE_ANIM_PATH)

    -- build animation
    local frames = {
      { 1, 1 },
      { 2, 3 },
      { 3, 3 },
      { 3, 6 - math.min(player:rapid_level(), 5) },
    }

    local animation = player:animation()
    animation:set_state("NAPALM_VULCAN", frames)
    animation:set_playback(Playback.Loop)

    animation:on_frame(2, function()
      Resources.play_audio(SFX)

      flare_sprite:reveal()
      flare_animation:set_state("DEFAULT")
      flare_animation:on_complete(function()
        flare_sprite:hide()
      end)

      local hit_tile = find_hittable_tile_ahead(player)

      if not hit_tile then
        return
      end

      -- Impact effect
      local facing = player:facing()

      local impact_artifact = Artifact.new()
      impact_artifact:set_facing(facing)
      impact_artifact:set_texture(VULCAN_IMPACT_TEXTURE)
      impact_artifact:set_layer(-3)
      impact_artifact:set_elevation(math.random(16, 32))

      local impact_anim = impact_artifact:animation()
      impact_anim:load(VULCAN_IMPACT_ANIM_PATH)
      impact_anim:set_state("DEFAULT")
      impact_anim:on_complete(function()
        impact_artifact:delete()
      end)

      Field.spawn(impact_artifact, hit_tile)

      -- attack

      local hit_props = HitProps.new(
        5 + player:attack_level(),
        Hit.None,
        Element.Fire,
        player:context()
      )

      spawn_vulcan_attack(
        player:team(),
        player:facing(),
        hit_tile,
        hit_props
      )
    end)

    animation:on_complete(function()
      if
          not player:input_has(Input.Held.Shoot) or
          is_holding_direction(player)
      then
        step:complete_step()
      end
    end)
  end

  player:queue_action(action)
end

---@param player Entity
function player_init(player)
  player:set_texture("battle.png")
  player:load_animation("battle.animation")
  player:set_height(58.0)
  player:set_charge_position(-1, -36)

  EmotionsLib.implement_supported_full(player)

  -- CC for 2x Fire chips
  player:add_aux_prop(
    AuxProp.new()
    :require_card_primary_element(Element.Fire)
    :require_charged_card()
    :require_card_time_freeze(false)
    :increase_card_multiplier(1)
  )

  player.calculate_card_charge_time_func = function(_, props)
    if not props.time_freeze and props.element == Element.Fire and props.can_boost then
      return 120
    end
  end

  player.charged_card_func = function(_, props)
    return Action.from_card(player, props)
  end

  -- attacks
  player:set_charge_with_shoot(false)

  player.on_update_func = function()
    if
        not player:input_has(Input.Pressed.Shoot) or
        player:is_inactionable() or
        player:has_actions() or
        is_holding_direction(player)
    then
      return
    end

    queue_napalm_vulcan(player)
  end

  -- fixed card
  local card = CardProperties.from_package(FIXED_CARD_ID, "N")
  player:set_fixed_card(card)
end
