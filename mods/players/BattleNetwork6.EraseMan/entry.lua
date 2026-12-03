---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")

---@type PanelStepLib
local PanelStepLib = require("dev.konstinople.library.panel_step")

local FIXED_CARD_ID = "BattleNetwork6.Class06.Fixed.004.Gregar"

local ERASE_BEAM_TEXTURE = bn_assets.load_texture("erase_beam.png")
local ERASE_BEAM_ANIM_PATH = bn_assets.fetch_animation_path("erase_beam.animation")
local BEAM_AUDIO = bn_assets.load_audio("eraseman_beam.ogg")

local CURSOR_TEXTURE = bn_assets.load_texture("erase_cursor.png")
local CURSOR_ANIM_PATH = bn_assets.fetch_animation_path("erase_cursor.animation")

local GHOST_TEXTURE = bn_assets.load_texture("eraseman_ghosts.png")
local GHOST_ANIM_PATH = "eraseman_ghosts.animation"
local GHOST_SFX = bn_assets.load_audio("bug_power.ogg")

local PANEL_STEP_GHOST_COLOR = Color.new(150, 56, 250)

local BOOM_TEXTURE = bn_assets.load_texture("bn4_spell_explosion.png")
local BOOM_ANIM_PATH = bn_assets.fetch_animation_path("bn4_spell_explosion.animation")

local SLASH_TEXTURE = Resources.load_texture("slash.png")
local SLASH_ANIM_PATH = "slash.animation"
local SLASH_SFX = bn_assets.load_audio("sword.ogg")

local CHARGE_TIMING = { 110, 100, 90, 85, 80 }

---@param player Entity
function player_init(player)
  player:set_height(55.0)
  player:load_animation("battle.animation")
  player:set_texture(Resources.load_texture("battle.png"))
  player:set_charge_position(5, -27)

  EmotionsLib.implement_supported_full(player)

  local traps_active = false
  local death_curse_active = false
  local defense_rules = {}

  -- +30 cursor chips
  player:add_aux_prop(
    AuxProp.new():require_card_element(Element.Cursor):increase_card_damage(30)
  )

  local death_curse_aux_prop = AuxProp.new():intercept_action(function(action)
    local card_properties = action:copy_card_properties()
    death_curse_active = card_properties.package_id ~= "" and
        (card_properties.element == Element.None or card_properties.element == Element.Cursor or card_properties.secondary_element == Element.Cursor)
    return action
  end)
  player:add_aux_prop(death_curse_aux_prop)

  player.on_battle_start_func = function(self)
    Field.find_characters(function(entity)
      -- already installed
      if defense_rules[entity:id()] then
        return false
      end

      -- create a new defense rule
      local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

      defense_rule.defense_func = function(defense, _, defender, hit_props)
        if defense:damage_blocked() then
          return
        end

        if hit_props.context.aggressor ~= player:id() or not death_curse_active then
          return
        end

        if defender:health() % 10 == 4 then
          defender:apply_status(Hit.BattleHPBug, 1)
        end
      end

      entity:add_defense_rule(defense_rule)
      defense_rules[entity:id()] = defense_rule

      return false
    end)
  end

  player.normal_attack_func = function(self)
    return Buster.new(self, false, player:attack_level())
  end

  player.calculate_charge_time_func = function()
    return CHARGE_TIMING[player:charge_level()] or CHARGE_TIMING[#CHARGE_TIMING]
  end

  player.charged_attack_func = function()
    local action = Action.new(player, "HEX_SICKLE_START")
    action:set_lockout(ActionLockout.new_sequence())

    local cursor = Artifact.new()
    cursor:set_layer(-10)
    cursor:set_texture(CURSOR_TEXTURE)
    cursor:load_animation(CURSOR_ANIM_PATH)
    local cursor_anim = cursor:animation()
    cursor_anim:set_state("DEFAULT")
    cursor_anim:set_playback(Playback.Loop)

    ---@type Tile
    local original_tile

    action.on_execute_func = function()
      player:set_counterable(true)
      Field.spawn(cursor, player:current_tile())

      original_tile = player:current_tile()
      original_tile:reserve_for(player)
    end

    -- targetting step
    local cursor_step = action:create_step()
    cursor_step.on_update_func = function()
      local enemy_spotted = false
      cursor:current_tile():find_characters(function(c)
        if c:hittable() and not c:is_team(player) then
          enemy_spotted = true
        end

        return false
      end)

      if not cursor or cursor:deleted() then
        cursor_step:complete_step()
      end

      if
          enemy_spotted or
          player:input_has(Input.Pressed.Use) or
          player:input_has(Input.Pressed.Shoot)
      then
        local tile = cursor:current_tile()
        cursor:cancel_movement()
        tile:add_entity(cursor)

        cursor_anim:set_state("LOCKED")
        cursor_step:complete_step()
        return
      end

      if cursor:is_moving() then
        return
      end

      local next_tile = cursor:get_tile(player:facing(), 1)

      if not next_tile then
        local target_tile = player:get_tile(player:facing(), 2)

        if target_tile then
          target_tile:add_entity(cursor)
        end

        cursor_anim:set_state("LOCKED")
        cursor_step:complete_step()
        return
      end

      cursor:slide(next_tile, 5)
    end

    -- warp step
    local warp_step = action:create_step()
    warp_step.on_update_func = function()
      local tile

      if cursor and not cursor:deleted() then
        tile = cursor:get_tile(player:facing_away(), 2)
      end
      local should_jump = false

      if not tile or player:is_immobile() or (not tile:is_walkable() and not player:ignoring_hole_tiles()) then
        tile = player:current_tile()
      end

      if player:facing() == Direction.Right then
        should_jump = tile:x() > player:current_tile():x()
      else
        should_jump = tile:x() < player:current_tile():x()
      end

      should_jump = should_jump and tile:is_shareable({ player:id() })

      if should_jump then
        tile:add_entity(player)
        -- todo: create ghost
      end

      warp_step:complete_step()
    end

    -- attack
    local attack_step = action:create_step()
    attack_step.on_update_func = function()
      attack_step.on_update_func = nil

      player:set_counterable(false)

      local animation = player:animation()
      animation:set_state("HEX_SICKLE")

      animation:on_complete(function()
        attack_step:complete_step()
      end)

      animation:on_frame(3, function()
        Resources.play_audio(SLASH_SFX)

        local facing = player:facing()
        local tile = player:get_tile(facing, 2)

        if tile then
          local spell = Spell.new(player:team())
          spell:set_facing(facing)
          spell:set_texture(SLASH_TEXTURE)

          local spell_anim = spell:animation()
          spell_anim:load(SLASH_ANIM_PATH)
          spell_anim:set_state("DEFAULT")
          spell_anim:set_playback(Playback.Once)
          spell_anim:on_complete(function()
            spell:delete()
          end)

          spell:set_hit_props(HitProps.new(
            50 + 20 * math.min(player:attack_level(), 5) + 10 * math.max(player:attack_level() - 5, 0),
            Hit.Flinch | Hit.Flash,
            Element.Cursor,
            player:context()
          ))

          spell.on_spawn_func = function()
            local center = spell:current_tile()

            spell:attack_tile(center)

            local up = center:get_tile(Direction.Up, 1)
            if up then spell:attack_tile(up) end

            local down = center:get_tile(Direction.Down, 1)
            if down then spell:attack_tile(down) end
          end

          Field.spawn(spell, tile)
        end
      end)
    end

    local remaining_end_lag = 24
    local end_lag_step = action:create_step()
    end_lag_step.on_update_func = function()
      remaining_end_lag = remaining_end_lag - 1

      if remaining_end_lag <= 0 then
        end_lag_step:complete_step()
      end
    end

    action.on_action_end_func = function()
      player:set_counterable(false)

      if original_tile then
        original_tile:remove_reservation_for(player)
        original_tile:add_entity(player)
      end

      cursor:delete()
    end

    return action
  end

  -- Special Cooldown handler
  local special_used = false

  player:create_component(Lifetime.CardSelectOpen).on_update_func = function()
    special_used = false
  end

  ---@param entity Entity
  local function create_boom(entity)
    local boom = Artifact.new()
    boom:set_facing(entity:facing())
    local sprite = boom:sprite()
    sprite:set_texture(BOOM_TEXTURE)
    boom:set_offset(math.random(-8, 8), math.random(-10, -30))

    local animation = boom:animation()
    boom:load_animation(BOOM_ANIM_PATH)
    animation:set_state("DARK_QUICK")
    animation:set_playback(Playback.Loop)
    animation:on_complete(function()
      boom:erase()
    end)

    Field.spawn(boom, entity:current_tile())
  end

  ---@param tile Tile
  ---@param delay number
  local function create_evil(tile, delay)
    local ghoul = Obstacle.new(player:team())
    ghoul:set_facing(player:facing())
    ghoul:enable_sharing_tile(true)
    ghoul:ignore_hole_tiles(true)
    ghoul:ignore_negative_tile_effects(true)

    local hit_props = HitProps.new(0, Hit.Root | Hit.Flinch, Element.None, player:context())
    hit_props.status_durations[Hit.Root] = 60
    ghoul:set_hit_props(hit_props)
    ghoul:set_health(player:attack_level() * 2)
    ghoul:enable_hitbox(false)

    local anim = ghoul:animation()
    ghoul:set_texture(GHOST_TEXTURE)
    anim:load(GHOST_ANIM_PATH)

    local attacking = false
    local loops = 1 + 3 * delay
    anim:set_state("SPAWN_FLICKER")
    anim:on_complete(function()
      anim:set_state("SPAWN_SWIRL")
      anim:set_playback(Playback.Loop)
      anim:on_complete(function()
        loops = loops - 1

        if loops > 0 then
          return
        end

        anim:set_state("SPAWN_GHOST")
        anim:on_complete(function()
          anim:set_state("LOOP")
          anim:set_playback(Playback.Loop)

          ghoul:enable_hitbox(true)
          attacking = true
        end)
      end)
    end)

    ghoul.on_spawn_func = function()
      Resources.play_audio(GHOST_SFX, AudioBehavior.NoOverlap)
    end

    local slide_duration = 2 + (6 - math.min(player:rapid_level(), 5)) * 3
    ghoul.on_update_func = function()
      if not attacking then return end

      ghoul:attack_tile()

      if ghoul:is_moving() then
        return
      end

      local dest = ghoul:get_tile(ghoul:facing(), 1)

      if not dest then
        ghoul:delete()
        return
      end

      ghoul:slide(dest, slide_duration)
    end

    local cursor_boost = player:attack_level() * 5
    ghoul.on_attack_func = function(self, other)
      local vuln_prop = AuxProp.new()
          :require_hit_flags_absent(Hit.Drain)
          :require_hit_element(Element.Cursor)
          :increase_pre_hit_damage(tostring(cursor_boost))
          :once()
      other:add_aux_prop(vuln_prop)
    end

    ghoul.on_collision_func = function()
      ghoul:delete()
    end

    ghoul.on_delete_func = function()
      create_boom(ghoul)
      ghoul:erase()
    end

    ghoul.can_move_to_func = function()
      return true
    end

    Field.spawn(ghoul, tile)
  end

  player.special_attack_func = function()
    if special_used then
      return
    end

    special_used = true

    local action = Action.new(player, "CHARACTER_SWING_HAND")
    action:override_animation_frames({
      { 1, 8 }, { 2, 3 }, { 3, 3 }, { 4, 24 },
    })

    action.on_execute_func = function()
      player:set_counterable(true)
    end

    action:on_anim_frame(3, function()
      player:set_counterable(false)

      local tiles = Field.find_tiles(function(tile)
        if tile:is_edge() or tile:is_reserved() then return false end
        if tile:team() ~= player:team() then return false end
        if tile:y() ~= player:current_tile():y() then return true end
        return false
      end)

      local i = 0
      while #tiles > 0 do
        local tile = table.remove(tiles, math.random(#tiles))
        create_evil(tile, i)
        i = i + 1

        -- remove tiles in the same row from the list for the next run
        for j = #tiles, 1, -1 do
          if tiles[j]:y() == tile:y() then
            tiles[j] = tiles[#tiles]
            tiles[#tiles] = nil
          end
        end
      end
    end)

    action.on_action_end_func = function()
      player:set_counterable(false)
    end

    return action
  end

  ---@param direc string
  local function create_beam_spell(direc)
    local spell = Spell.new()
    spell:set_texture(ERASE_BEAM_TEXTURE)

    local animation = spell:animation()
    animation:load(ERASE_BEAM_ANIM_PATH)
    animation:set_state(direc)
    animation:set_playback(Playback.Loop)

    local remaining_time = 40
    spell.on_update_func = function()
      spell:attack_tile()

      remaining_time = remaining_time - 1

      if remaining_time <= 0 then
        spell:delete()
      end
    end

    spell.on_attack_func = function(_, other)
      local particle = bn_assets.HitParticle.new("ELEC")

      local movement_offset = other:movement_offset()
      particle:set_offset(
        movement_offset.x + math.random(-16, 16),
        movement_offset.y + math.random(-16, 16) - other:height() // 2
      )

      Field.spawn(particle, spell:current_tile())
    end

    return spell
  end

  ---@param class CardClass
  local function spawn_beam(class, direc)
    local hit_props = HitProps.new(player:attack_level() * 10, Hit.Paralyze | Hit.PierceInvis | Hit.PierceGuard,
      Element.Cursor, player:context())

    if class == CardClass.Standard then
      hit_props.status_durations[Hit.Paralyze] = 120
    elseif class == CardClass.Mega or class == CardClass.Dark then
      hit_props.damage = 100 + player:attack_level() * 10
      hit_props.status_durations[Hit.Paralyze] = 150
    else
      hit_props.damage = 200 + player:attack_level() * 10
      hit_props.status_durations[Hit.Paralyze] = 180
    end

    local tile = player:get_tile(player:facing(), 1)

    if direc == "FORWARD" then
      tile = player:get_tile(player:facing(), 1)
      while tile do
        local spell = create_beam_spell(direc)
        spell:set_team(player:team())
        spell:set_facing(player:facing())
        spell:set_hit_props(hit_props)
        spell:set_elevation(38)
        Field.spawn(spell, tile)

        tile = tile:get_tile(player:facing(), 1)
      end
    elseif direc == "UP" then
      tile = player:get_tile(player:facing(), 1):get_tile(Direction.Up, 1)
      while tile do
        local spell = create_beam_spell(direc)
        spell:set_team(player:team())
        spell:set_facing(player:facing())
        spell:set_hit_props(hit_props)
        spell:set_elevation(38)
        Field.spawn(spell, tile)

        tile = tile:get_tile(player:facing(), 1):get_tile(Direction.Up, 1)
      end
    elseif direc == "DOWN" then
      tile = player:get_tile(player:facing(), 1):get_tile(Direction.Down, 1)
      while tile do
        local spell = create_beam_spell(direc)
        spell:set_team(player:team())
        spell:set_facing(player:facing())
        spell:set_hit_props(hit_props)
        spell:set_elevation(38)
        Field.spawn(spell, tile)

        tile = tile:get_tile(player:facing(), 1):get_tile(Direction.Down, 1)
      end
    end
  end

  ---@param class CardClass
  ---@param targ_tile Tile
  local function beam_action(class, targ_tile)
    local direc = "FORWARD"
    local chosen_tile = targ_tile:get_tile(player:facing_away(), 1)

    if not chosen_tile or (not chosen_tile:is_walkable() and not player:ignoring_hole_tiles()) or chosen_tile:is_edge() or chosen_tile:is_reserved() then
      if targ_tile and (targ_tile:get_tile(Direction.Up, 1):is_walkable() or player:ignoring_hole_tiles()) and not targ_tile:get_tile(Direction.Up, 1):is_edge() and not targ_tile:get_tile(Direction.Up, 1):is_reserved() then
        chosen_tile = targ_tile:get_tile(player:facing_away(), 1):get_tile(Direction.Up, 1)
        direc = "DOWN"
      elseif targ_tile and (targ_tile:get_tile(Direction.Down, 1):is_walkable() or player:ignoring_hole_tiles()) and not targ_tile:get_tile(Direction.Down, 1):is_edge() and not targ_tile:get_tile(Direction.Down, 1):is_reserved() then
        chosen_tile = targ_tile:get_tile(player:facing_away(), 1):get_tile(Direction.Down, 1)
        direc = "UP"
      end
    elseif not chosen_tile then
      chosen_tile = player:current_tile()
      direc = "FORWARD"
    end

    local panel_step = PanelStepLib.new_panel_step()
    panel_step:set_ghost_color(PANEL_STEP_GHOST_COLOR)
    panel_step:set_return_frame(65)
    panel_step:set_dest_func(function()
      return chosen_tile
    end)

    return panel_step:create_action(player, function(action)
      local init_step = action:create_step()

      action:on_execute(function()
        local animation = player:animation()
        animation:set_state("BEAM")
        animation:on_complete(function()
          player:set_counterable(false)

          init_step:complete_step()
          spawn_beam(class, direc)

          Resources.play_audio(BEAM_AUDIO)
        end)
      end)

      init_step.on_update_func = function()
        init_step.on_update_func = nil
        player:set_counterable(true)
      end

      local remaining_wait_time = 50
      local wait_step = action:create_step()
      wait_step.on_update_func = function()
        remaining_wait_time = remaining_wait_time - 1

        if remaining_wait_time <= 0 then
          wait_step:complete_step()
        end
      end

      action:on_end(function()
        player:set_counterable(false)
      end)
    end)
  end

  ---@param tile_x number
  ---@param tile_y number
  ---@param class CardClass
  local function para_trap(tile_x, tile_y, class)
    tile_x = math.max(1, math.min(Field.width() - 2, tile_x))

    local tile = Field.tile_at(tile_x, tile_y)

    if not tile or tile:is_edge() then
      -- wrap around

      local field_h = Field.height()

      if tile_y <= 0 then
        -- below top edge, wrap to bottom
        tile_y = tile_y + field_h - 2
      elseif tile_y >= field_h - 1 then
        -- below bottom edge, wrap to top
        tile_y = field_h - tile_y
      end

      tile = Field.tile_at(tile_x, tile_y)
    end

    if not tile or tile:is_edge() then
      return
    end

    local spell = Spell.new(player:team())
    spell:set_facing(player:facing())

    local hit_props = HitProps.new(
      0,
      Hit.Root | Hit.Paralyze | Hit.PierceInvis,
      Element.None
    )

    local activate = 30
    local expire = 60 * 8

    if class == CardClass.Standard then
      hit_props.status_durations[Hit.Paralyze] = 90
    elseif class == CardClass.Mega or class == CardClass.Dark then
      hit_props.status_durations[Hit.Paralyze] = 150
      expire = 60 * 12
    else
      hit_props.status_durations[Hit.Paralyze] = 240
      expire = 60 * 16
    end

    spell:set_hit_props(hit_props)
    spell:set_texture(CURSOR_TEXTURE)
    spell:set_tile_highlight(Highlight.Flash)

    local animation = spell:animation()
    animation:load(CURSOR_ANIM_PATH)
    animation:set_state("LOCKED")
    animation:set_playback(Playback.Loop)

    spell.on_spawn_func = function()
      Resources.play_audio(BEAM_AUDIO)
    end

    local landed = false

    spell.on_update_func = function(self)
      if traps_active then
        self:delete()
        return
      end

      if expire <= 0 then
        expire = 200
        animation:set_state("LOCKED")
        animation:on_complete(function()
          self:delete()
        end)
      end

      if activate == 1 then
        if animation:state() ~= "DEFAULT" then
          animation:set_state("DEFAULT")
          animation:set_playback(Playback.Loop)
          spell:set_tile_highlight(Highlight.None)
        end
      elseif activate <= 0 then
        self:attack_tile()
      end

      expire = expire - 1
      activate = activate - 1
    end

    spell.on_attack_func = function(self, other)
      if not Character.from(other) then
        return
      end

      if traps_active then
        return
      end

      traps_active = true
      landed = true

      -- queue
      if not player:deleted() then
        player:queue_action(beam_action(class, other:current_tile()))
      end

      -- despawn
      local remaining_time = 60
      spell.on_update_func = function()
        if remaining_time > 0 then
          remaining_time = remaining_time - 1
          return
        end

        self:delete()
      end
    end

    spell.on_collision_func = function(self)
      animation:set_state("LOCKED")
      animation:on_complete(function()
        if not landed then
          self:delete()
        end
      end)
    end

    Field.spawn(spell, tile)
  end

  ---@param class CardClass
  local function para_setup(class)
    local action = Action.new(player, "BEAM_START")
    action:override_animation_frames({
      { 1, 6 }, { 2, 6 }, { 3, 6 }, { 4, 30 }
    })

    action.on_execute_func = function()
      player:set_counterable(true)
    end

    action:on_anim_frame(2, function()
      local current_tile = player:current_tile()
      local x = current_tile:x()
      local y = current_tile:y()

      local x_multiplier = 1

      if player:facing() == Direction.Left then
        x_multiplier = -1
      end

      local target_x = x + x_multiplier * 3

      if class == CardClass.Standard then
        para_trap(target_x, y, class)
      elseif class == CardClass.Mega or class == CardClass.Dark then
        para_trap(target_x, y - 1, class)
        para_trap(target_x, y + 1, class)
      else
        para_trap(target_x - 1, y - 1, class)
        para_trap(target_x + 1, y, class)
        para_trap(target_x - 1, y + 1, class)
      end
    end)

    action:on_anim_frame(3, function()
      player:set_counterable(false)
    end)

    action.on_action_end_func = function()
      player:set_counterable(false)
    end

    return action
  end

  player.calculate_card_charge_time_func = function(self, card_properties)
    if card_properties.hit_flags & Hit.Paralyze ~= 0 then
      return 90
    end
  end

  player.charged_card_func = function(self, card_properties)
    traps_active = false
    return para_setup(card_properties.card_class)
  end

  -- fixed card
  local card = CardProperties.from_package(FIXED_CARD_ID, "K")
  player:set_fixed_card(card)
end
