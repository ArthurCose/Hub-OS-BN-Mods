local GutsBuster = require("BattleNetwork4.Action.GutsMachGun")

---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()

  local can_use_guts_buster = true
  local guts_invuln_cooldown, guts_timer, mash_count = 0, 0, 0

  soul_manager:create_form({
    element = Element.None,
    required_element = Element.None,
    require_hit_flag = Hit.PierceGround,
    folder_path = _folder_path,

    overlay_texture = "guts_punch.png",
    overlay_anim_path = "guts_punch.animation",

    on_activate_func = function(form)
      local damage_plus_thirty = AuxProp.new()
          :require_card_primary_element(Element.None)
          :increase_card_damage(30)
      player:add_aux_prop(damage_plus_thirty)

      Field.shake(12, 40)

      form.on_update_func = function(self)
        if guts_invuln_cooldown > 0 then
          guts_invuln_cooldown = guts_invuln_cooldown - 1
        end

        if player:input_has(Input.Pressed.Shoot)
            and can_use_guts_buster == true
            and not player:has_actions()
            and not player:is_inactionable()
            and not player:is_moving()
            and not TurnGauge.frozen()
        then
          mash_count = mash_count + 1
          guts_timer = 0
        end

        if mash_count == 6 then
          guts_timer = 0
          mash_count = 0
          can_use_guts_buster = false

          local action = GutsBuster.new(player, 10)

          if guts_invuln_cooldown == 0 then
            action.on_execute_func = function()
              player:apply_status(Hit.Invincible, 40)
            end
          end

          action.on_action_end_func = function()
            can_use_guts_buster = true
            guts_invuln_cooldown = 240
          end

          player:queue_action(action)
        end

        guts_timer = guts_timer + 1

        if guts_timer > 10 then
          guts_timer = 0
          mash_count = 0
        end
      end

      return function()
        player:remove_aux_prop(damage_plus_thirty)
      end
    end,

    charged_attack_func = function()
      local action = Action.new(player, "CHARACTER_SPECIAL")

      action.on_execute_func = function()
        local facing = player:facing()
        local tile = player:get_tile(facing, 1)

        if not tile then
          return
        end

        local spell = Spell.new(player:team())
        spell:set_tile_highlight(Highlight.Flash)

        spell:set_hit_props(
          HitProps.new(
            60,
            Hit.NoCounter,
            Element.None,
            Element.None,
            player:context()
          )
        )
        local can_spell_attack = false

        spell.on_update_func = function(self)
          if can_spell_attack == true then self:attack_tile() end
        end

        action:on_anim_frame(3, function()
          can_spell_attack = true

          spell:set_tile_highlight(Highlight.Solid)
        end)

        action.on_action_end_func = function()
          spell:erase()
        end

        spell.on_attack_func = function(self, other)
          if Obstacle.from(other) == nil then return end
          other:hit(
            HitProps.new(
              0,
              Hit.Drain | Hit.Drag,
              Element.None,
              Element.None,
              player:context(),
              Drag.new(facing, 1)
            )
          )
        end

        Field.spawn(spell, tile)
      end

      return action
    end,
  })
end
