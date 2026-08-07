local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type PanelStepLib
local PanelStepLib = require("dev.konstinople.library.panel_step")

local FIXED_CARD_ID = "BattleNetwork6.Class06.Fixed.003.Gregar"

local CHARGE_TIMING = { 100, 90, 80, 75, 70 }

local KUNAI_TEXTURE = bn_assets.load_texture("bn6_kunai.png")
local KUNAI_ANIMATION_PATH = bn_assets.fetch_animation_path("bn6_kunai.animation")
local KUNAI_SHADOW = bn_assets.fetch_animation_path("bn6_kunai_shadow.png")
local SPIN_KUNAI_SFX = bn_assets.load_audio("kunai_spin.ogg")
local THROW_KUNAI_SFX = bn_assets.load_audio("physical_projectile.ogg")

local SLASH_SFX = bn_assets.load_audio("sword.ogg")
local panel_step = PanelStepLib.new_panel_step()

---@param player Entity
function player_init(player)
  player:set_height(43.0)
  player:load_animation("battle.animation")
  player:set_texture(Resources.load_texture("battle.png"))
  player:set_charge_position(2, -18)

  local sword_boost_aux_prop = AuxProp.new()
      :require_card_element(Element.Sword)
      :require_card_time_freeze(false)
      :increase_card_damage(50)
  player:add_aux_prop(sword_boost_aux_prop)

  player.normal_attack_func = function(self)
    return Buster.new(self, false, player:attack_level())
  end

  player.calculate_charge_time_func = function()
    return CHARGE_TIMING[player:charge_level()] or CHARGE_TIMING[#CHARGE_TIMING]
  end

  player.charged_attack_func = function()
    local action = Action.new(player, "CHARACTER_SWING_HAND")
    action:override_animation_frames({ { 1, 2 }, { 2, 2 }, { 3, 2 }, { 4, 40 } })

    action.on_execute_func = function()
      Resources.play_audio(SPIN_KUNAI_SFX)

      local function spawn_kunai(tile, delay)
        if not tile or tile:is_edge() then
          return
        end

        local spell = Spell.new(player:team())
        spell:set_facing(player:facing())
        spell:set_texture(KUNAI_TEXTURE)
        spell:set_shadow(KUNAI_SHADOW)
        spell:set_elevation(20)

        spell:set_hit_props(HitProps.new(
          5 * math.min(player:attack_level(), 5) + 5,
          Hit.Flinch,
          Element.Sword,
          player:context()
        ))

        local spell_anim = spell:animation()
        spell_anim:load(KUNAI_ANIMATION_PATH)
        spell_anim:set_state("SPIN")
        spell_anim:set_playback(Playback.Loop)
        spell_anim:on_complete(function()
        end)

        local loops = 0
        spell_anim:on_frame(6, function()
          if loops == delay then
            spell_anim:set_state("POINT")

            spell:set_hit_props(HitProps.new(
              10 * player:attack_level() + 15,
              Hit.Flinch | Hit.Flash,
              Element.Sword,
              player:context()
            ))
          end

          spell:attack_tile()
          if loops ~= delay then loops = loops + 1 end
        end)

        spell.on_spawn_func = function()
          spell:attack_tile()
        end

        local time = 0
        spell.on_update_func = function()
          if loops == delay then
            time = time + 1
          end

          if time < 35 then
            return
          elseif time == 35 then
            Resources.play_audio(THROW_KUNAI_SFX)
          end

          spell:attack_tile()


          if spell:is_moving() then
            return
          end

          local next_tile = spell:get_tile(spell:facing(), 1)

          if not next_tile then
            spell:delete()
            return
          end

          spell:slide(next_tile, 7)
        end

        spell.on_collision_func = function()
          if time >= 35 then
            spell:delete()
          end
        end

        Field.spawn(spell, tile)
      end

      local facing = player:facing()
      local rng = math.random(2, 3)
      spawn_kunai(player:get_tile(facing, 1), 1)
      spawn_kunai(player:get_tile(Direction.Up, 1), rng)
      if rng == 2 then
        spawn_kunai(player:get_tile(Direction.Down, 1), 3)
      else
        spawn_kunai(player:get_tile(Direction.Down, 1), 2)
      end
    end

    return action
  end

  -- -- fixed card
  local card = CardProperties.from_package(FIXED_CARD_ID, "S")
  player:set_fixed_card(card)

  local function slice_dice(card_properties, elem, target_tile)
    panel_step:set_return_frame(85)
    panel_step:set_dest_func(function(player)
      return target_tile:get_tile(player:facing_away(), 1)
    end)
    local whiff = true
    local enemy = nil
    --local obj_props = HitProps.new(0, Hit.None, Element.None, player:context())

    local action = Action.new(player, "SLICE_DICE")
    action:override_animation_frames({ { 1, 1 }, { 2, 3 }, { 3, 5 }, { 4, 3 }, { 5, 8 }, { 6, 4 }, { 7, 3 }, { 8, 20 }, { 8, 15 }, { 9, 2 }, { 10, 2 }, { 11, 2 }, { 12, 20 } })

    action.on_execute_func = function(self, player)
      player:set_counterable(true)

      self:on_anim_frame(3, function()
        player:set_counterable(false)
        Resources.play_audio(SLASH_SFX)
        local spell = Spell.new(player:team())
        spell:set_facing(player:facing())
        local props_one = HitProps.new(math.floor(card_properties.damage / 16) * 5, Hit.Flinch, Element.Sword,player:context())
        --spell:set_hit_props(obj_props)
        spell:set_hit_props(props_one)
        local time = 0
        spell.on_update_func = function()
          time = time + 1

          spell:attack_tiles(
            {
              target_tile,
              target_tile:get_tile(Direction.Up, 1),
              target_tile:get_tile(Direction.Down, 1),
            }
          )

          if time >= 5 then
            spell:delete()
          end
        end

        spell.on_attack_func = function(self, other)
          if Character.from(other) and other:current_tile() ~= target_tile then
            other:cancel_movement()
            other:slide(target_tile, 4)
          end
        end

        spell.on_collision_func = function(self, other)
          --[[
          if Character.from(other) then
            local hitbox = Hitbox.new(spell:team())
            hitbox:set_hit_props(props_one)
            Field.spawn(hitbox, other:current_tile())
          end
          ]]
        end

        Field.spawn(spell, target_tile)
      end)

      -- Second slash happens here
      self:on_anim_frame(5, function()
        Resources.play_audio(SLASH_SFX)
        local spell = Spell.new(player:team())
        spell:set_facing(player:facing())
        local damage = math.floor(card_properties.damage / 10) * 5 + math.min(5, player:attack_level()) * 5
        local drainD = math.max(1, card_properties.damage // 25)
        local props_two = HitProps.new(damage, card_properties.hit_flags & ~Hit.Flash | Hit.Cage, Element.Sword, elem,
          player:context())
        local drain_prop = HitProps.new(drainD, Hit.Drain | Hit.PierceInvis, Element.None, player:context())
        props_two.status_durations[Hit.Cage] = 60
        --spell:set_hit_props(obj_props)
        spell:set_hit_props(props_two)
        local time = 0
        local hit = false
        local reps = 0
        spell.on_update_func = function()
          time = time + 1

          if not hit then
            spell:attack_tile()
            spell:attack_tile(target_tile:get_tile(spell:facing(), 1))
          elseif reps < 5 and time % 6 == 0 then
            spell:attack_tile()
            reps = reps + 1
          end

          if time >= 40 then
            spell:delete()
          end
        end

        spell.on_attack_func = function(self, other)
          if Character.from(other) then
            other:cancel_movement()
            other:cancel_actions()
            whiff = false
            enemy = other
          end
          player:enable_hitbox(false)
          if not hit then
            other:cancel_movement()
            spell:set_hit_props(drain_prop)
            hit = true
          end
        end

        spell.on_collision_func = function(self, other)
          --[[
          if Character.from(other) then
            local hitbox = Hitbox.new(spell:team())
            hitbox:set_hit_props(props_two)
            Field.spawn(hitbox, other:current_tile())
          end
          ]]
        end

        Field.spawn(spell, target_tile)
      end)

      self:on_anim_frame(6, function()
        if enemy then
          player:get_tile(player:facing(), 1):add_entity(enemy)
          enemy:set_elevation(15)
          local hit_fx = bn_assets.HitParticle.new("BLOOD", math.random(-10, 10), math.random(-10, 10) - enemy:height() /
          2)
          Field.spawn(hit_fx, enemy:current_tile())
        end
      end)


      self:on_anim_frame(9, function()
        -- Cancel if you whiffed
        if whiff then player:cancel_actions() end
      end)

      -- Start of throw
      self:on_anim_frame(11, function()
        Resources.play_audio(SLASH_SFX)
        local spell = Spell.new(player:team())
        spell:set_facing(player:facing())
        local props_three = HitProps.new(player:attack_level() * 5, Hit.Flinch | Hit.Drag | Hit.PierceInvis, Element
        .None, player:context(), Drag.new(player:facing(), Field.width()))
        --local finl_props = HitProps.new(0, Hit.Drag, Element.None, player:context(), Drag.new(player:facing(), Field.width()))
        --spell:set_hit_props(finl_props)
        spell:set_hit_props(props_three)
        spell.on_update_func = function()
          spell:attack_tile()
          spell:delete()
        end

        spell.on_attack_func = function(self, other)
          if other:elevation() > 0 then
            other:set_elevation(0)
          end
        end

        spell.on_collision_func = function(self, other)
          --[[
          if Character.from(other) then
            local hitbox = Hitbox.new(spell:team())
            hitbox:set_hit_props(props_three)
            Field.spawn(hitbox, other:current_tile())
          end
          ]]
        end

        Field.spawn(spell, target_tile)
      end)
    end

    action.on_action_end_func = function()
      player:enable_hitbox(true)
      if enemy ~= nil then
        enemy:set_elevation(0)
      end
    end

    action = panel_step:wrap_action(action)
    return action
  end

  local function special_kunai(card_properties, elem)
    local action = Action.new(player, "CHARACTER_SWING_HAND")
    action:override_animation_frames({ { 1, 2 }, { 2, 2 }, { 3, 2 }, { 4, 30 } })

    action.on_execute_func = function()
      local function spawn_kunai(tile)
        if not tile or tile:is_edge() then
          return
        end

        local spell = Spell.new(player:team())
        spell:set_facing(player:facing())
        spell:set_texture(KUNAI_TEXTURE)
        spell:set_shadow(KUNAI_SHADOW)
        spell:set_elevation(20)

        local spell_anim = spell:animation()
        spell_anim:load(KUNAI_ANIMATION_PATH)
        spell_anim:set_state("POINT")
        spell_anim:set_playback(Playback.Loop)

        local props = HitProps.new(math.min(5, player:attack_level()) * 5, Hit.Flinch, Element.Sword, player:context())
        --local obj_props = HitProps.new(0, Hit.None, Element.None, player:context())
        spell:set_hit_props(props)

        spell.on_spawn_func = function()
          Resources.play_audio(THROW_KUNAI_SFX, AudioBehavior.NoOverlap)
        end

        spell.on_update_func = function()
          --[[
          spell:current_tile():find_entities(function(ent)
            if Character.from(ent) then
              spell:set_hit_props(props)
            elseif Obstacle.from(ent) then
              spell:set_hit_props(obj_props)
            end
          end)
          ]]
          spell:attack_tile()

          if spell:is_moving() then
            return
          end

          local next_tile = spell:get_tile(spell:facing(), 1)

          if not next_tile then
            spell:delete()
            return
          end

          spell:slide(next_tile, 7)
        end

        spell.on_collision_func = function(self, other)
          player:cancel_actions()
          player:queue_action(slice_dice(card_properties, elem, other:current_tile()))
          spell:delete()
        end

        Field.spawn(spell, tile)
      end

      local facing = player:facing()
      spawn_kunai(player:get_tile(facing, 1))
    end

    return action
  end

  -- Chip charge
  player.calculate_card_charge_time_func = function(self, card_properties)
    if card_properties.damage >= 1 and (card_properties.element == Element.Sword or card_properties.secondary_element == Element.Sword or card_properties.element == Element.None) then
      return 60
    end
  end

  player.charged_card_func = function(self, card_properties)
    local elem = nil
    if card_properties.secondary_element ~= Element.Sword then
      elem = card_properties.secondary_element
    elseif card_properties.element ~= Element.Sword then
      elem = card_properties.element
    end
    return special_kunai(card_properties, elem)
  end

  -- emotions
  EmotionsLib.implement_supported_full(player)

  -- intro
  player.intro_func = function()
    local action = Action.new(player, "SLASH_FORWARD")
    action:set_lockout(ActionLockout.new_sequence())

    local time = 0
    local step = action:create_step()
    step.on_update_func = function()
      if time > 42 then
        step:complete_step()
      end

      time = time + 1
    end

    action.on_execute_func = function()
      Resources.play_audio(SLASH_SFX)

      local animation = player:animation()
      animation:on_complete(function()
        Resources.play_audio(SLASH_SFX)

        animation:set_state("SLASH_DOWN")
        animation:on_complete(function()
          animation:set_state("ROLLING_SLASH_END")
        end)
      end)
    end

    return action
  end
end
