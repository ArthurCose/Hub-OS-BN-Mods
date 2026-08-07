---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.FallingRock
local FallingRockLib = require("BattleNetwork.FallingRock")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ palette = Resources.load_texture("battle.palette2.png") })

local MACE_TEXTURE = bn_assets.load_texture("navi_knightman_mace.png")
local MACE_ANIM_PATH = bn_assets.fetch_animation_path("navi_knightman_mace.animation")
local MACE_OVERLAY_ANIM_PATH = bn_assets.fetch_animation_path("navi_knightman_mace_overlay.animation")

-- not sure where to find this
local MACE_SFX = bn_assets.load_audio("dust_chute2.ogg")

local LAND_SFX = bn_assets.load_audio("golmhit_high.ogg")

local FIXED_CARD_ID = "BattleNetwork5.Class06.Fixed.005.Colonel"

local CHARGE_TIMING = { 120, 110, 100, 95, 90 }

---@param player Entity
local function apply_stone_body(player)
  local cleanup

  player:sprite():set_shader_effect(SpriteShaderEffect.Grayscale)

  ---@type DefenseRule?
  local stone_defense_rule = DefenseRule.new(DefensePriority.Body, DefenseOrder.CollisionOnly)

  local no_flash_aux_prop = AuxProp.new()
      :declare_immunity(Hit.Flash | Hit.Flinch)

  player:add_aux_prop(no_flash_aux_prop)

  local stone_bod_aux_prop = AuxProp.new()
      :require_hit_flags_absent(Hit.PierceGuard | Hit.Drain)
      :decrease_hit_damage("DAMAGE - 1")

  player:add_aux_prop(stone_bod_aux_prop)

  local weakness_prop = AuxProp.new()
      :require_hit_flags(Hit.PierceGuard)
      :increase_hit_damage("DAMAGE")
      :with_callback(function()
        local alert_artifact = Alert.new()
        alert_artifact:sprite():set_never_flip(true)

        local movement_offset = player:movement_offset()
        alert_artifact:set_offset(movement_offset.x, movement_offset.y - player:height())

        Field.spawn(alert_artifact, player:current_tile())

        cleanup()
      end)

  player:add_aux_prop(weakness_prop)

  stone_defense_rule.on_replace_func = function()
    cleanup()
  end

  player:add_defense_rule(stone_defense_rule --[[@as DefenseRule]])

  cleanup = function()
    if stone_defense_rule then
      player:remove_aux_prop(no_flash_aux_prop)
      player:remove_defense_rule(stone_defense_rule)
      player:remove_aux_prop(stone_bod_aux_prop)
      player:remove_aux_prop(weakness_prop)
      stone_defense_rule = nil
      player:sprite():set_shader_effect(SpriteShaderEffect.None)
    end
  end

  return cleanup
end

local JUMP_START_FRAMES = { { 1, 1 }, { 2, 1 }, { 3, 3 }, { 4, 34 } }
local JUMP_END_FRAMES = { { 1, 1 }, { 2, 2 }, { 3, 1 }, { 4, 1 }, { 5, 1 }, { 6, 1 } }

---@param player Entity
local function create_stone_body_action(player)
  local action = Action.new(player)
  action:set_lockout(ActionLockout.new_sequence())

  local idle_time = 0
  local idle_step = action:create_step()
  idle_step.on_update_func = function()
    idle_time = idle_time + 1

    if idle_time > 60 then
      -- end the action
      -- we only advance steps on hit, which causes this step complete early
      action:end_action()
    end
  end

  local jump_step = action:create_step()
  jump_step.on_update_func = function()
    jump_step.on_update_func = nil

    local animation = player:animation()
    animation:set_state("CHARACTER_MOVE", JUMP_START_FRAMES)

    animation:on_frame(4, function()
      player:jump(player:current_tile(), 76, 36)
      player:enable_hitbox(false)
    end)

    animation:on_complete(function()
      player:enable_hitbox(true)
      Resources.play_audio(LAND_SFX)
      Field.shake(4, 16)

      local hit_props = HitProps.new(
        20 * player:attack_level(),
        Hit.Flinch | Hit.Flash | Hit.PierceGuard,
        Element.None
      )

      local ally_team = player:team()
      FallingRockLib.crack_tiles(ally_team, 1)  -- crack enemy tiles by using our team as the source
      FallingRockLib.crack_tiles(Team.Other, 1) -- crack a random tile
      FallingRockLib.spawn_falling_rocks(ally_team, 2, hit_props)

      animation:set_state("CHARACTER_MOVE_END", JUMP_END_FRAMES)
      animation:on_complete(function()
        jump_step:complete_step()
      end)
    end)
  end

  action.on_execute_func = function(self, owner)
    local clear_stone_body = apply_stone_body(player)
    action:on_end(clear_stone_body)

    player:remove_status(Hit.Flash)

    -- local hit_detection = AuxProp.new()
    --     :require_hit_damage(Compare.GE, 0)
    --     :require_hit_flags_absent(Hit.Drain)
    --     :with_callback(function()
    --       idle_step:complete_step()
    --       clear_stone_body()
    --     end)

    -- owner:add_aux_prop(hit_detection)

    action:on_end(function()
      -- owner:remove_aux_prop(hit_detection)
    end)
  end

  action.on_action_end_func = function()
    player:enable_hitbox(true)
  end

  return action
end

---@param player Entity
function player_init(player)
  player:set_height(64.0)
  player:set_texture("battle.grayscale.png")
  player:set_palette("battle.palette.png")
  player:load_animation("battle.animation")

  skins:apply_on_input(player, function(alternate_index)
    if alternate_index == 1 then
      player:set_name("KnghtMn\u{e001}")
    end
  end)

  player:set_charge_position(2, -34)
  player:set_shadow(Resources.load_texture("shadow.png"), "shadow.animation")

  local super_armor = AuxProp.new():declare_immunity(Hit.Flinch)
  player:add_aux_prop(super_armor)

  local mace_overlay = player:create_sync_node()
  local mace_overlay_sprite = mace_overlay:sprite()
  mace_overlay_sprite:set_texture(MACE_TEXTURE)
  mace_overlay_sprite:use_root_shader()
  mace_overlay:animation():load(MACE_OVERLAY_ANIM_PATH)

  -- emotions
  local emotions = EmotionsLib.implement_supported_full(player)
  emotions.synchro:set_ring_animation_state("BIG")

  -- attacks
  player.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  player.calculate_charge_time_func = function()
    return CHARGE_TIMING[player:charge_level()] or CHARGE_TIMING[#CHARGE_TIMING]
  end

  player.charged_attack_func = function()
    local action = Action.new(player, "ROYAL_WRECKING_BALL")

    local spell = Spell.new(player:team())
    spell:set_facing(player:facing())
    spell:set_elevation(16)
    spell:set_hit_props(HitProps.new(
      60 + player:attack_level() * 20,
      Hit.Flinch | Hit.Flash | Hit.PierceGuard,
      Element.Break,
      player:context()
    ))

    spell:set_texture(MACE_TEXTURE)
    local spell_anim = spell:animation()
    spell_anim:load(MACE_ANIM_PATH)
    spell_anim:set_state("DEFAULT")

    local time = 0
    local max_spell_time = 22
    local radius_x = 40
    local radius_y = 24

    spell.on_update_func = function()
      local angle_vel = -math.pi * 2 / max_spell_time
      local angle = math.pi + angle_vel * time

      local offset_x = math.cos(angle) * radius_x
      local offset_y = math.sin(angle) * radius_y

      if spell:facing() == Direction.Left then
        offset_x = -offset_x
      end

      spell:set_movement_offset(offset_x, offset_y)

      -- resolve the tile to attack based on visual position
      local attack_direction = Direction.None

      if offset_x < -radius_x // 2 then
        attack_direction = Direction.Left
      elseif offset_x > radius_x // 2 then
        attack_direction = Direction.Right
      end

      if offset_y < -radius_y // 2 then
        attack_direction = Direction.join(attack_direction, Direction.Up)
      elseif offset_y > radius_y // 2 then
        attack_direction = Direction.join(attack_direction, Direction.Down)
      end

      local tile = spell:get_tile(attack_direction, 1)

      if tile then
        spell:attack_tile(tile)
        tile:set_highlight(Highlight.Solid)
      end

      -- update time and try to delete
      time = time + 1

      if time == max_spell_time then
        spell:delete()
      end
    end

    action.on_execute_func = function()
      Resources.play_audio(MACE_SFX)
      Field.spawn(spell, player:current_tile())
    end

    action.on_action_end_func = function()
      spell:delete()
    end

    return action
  end

  -- special

  local special_movements = 3
  local prev_tile = player:current_tile()
  local special_component = player:create_component(Lifetime.ActiveBattle)

  special_component.on_update_func = function()
    local tile = player:current_tile()

    if tile ~= prev_tile then
      prev_tile = tile
      special_movements = special_movements + 1
    end
  end

  player.special_attack_func = function()
    if special_movements < 3 then
      return
    end

    special_movements = 0

    return create_stone_body_action(player)
  end

  local animation = player:animation()
  player.movement_func = function(_, direction)
    local horizontal, vertical = Direction.split(direction)

    if vertical == Direction.None then
      direction = horizontal
    else
      direction = vertical
    end

    local tile = player:get_tile(direction, 1)

    if not tile or not player:can_move_to(tile) then
      return
    end

    local movement = Movement.new_teleport(tile)
    movement.delay = 4
    movement.endlag = 15

    tile:reserve_for(player)
    movement.on_end_func = function()
      tile:remove_reservation_for(player)
    end

    player:queue_movement(movement)

    animation:set_state("CHARACTER_MOVE", { { 1, 1 }, { 2, 1 }, { 3, 1 } })
    animation:on_complete(function()
      animation:set_state("CHARACTER_MOVE_END")
    end)
  end

  -- fixed card
  local card = CardProperties.from_package(FIXED_CARD_ID, "K")
  player:set_fixed_card(card)
end
