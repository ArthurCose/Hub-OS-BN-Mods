local bn_assets = require("BattleNetwork.Assets")

---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()

  soul_manager:create_form({
    element = Element.Fire,
    required_element = Element.Fire,
    folder_path = _folder_path,

    overlay_texture = "idle_overlay.png",
    overlay_anim_path = "idle_overlay.animation",

    on_activate_func = function(form)
      form.on_update_func = function()
        -- Lava Panel healing
        local player_tile = player:current_tile()
        if player_tile:state() == TileState.Lava then
          player_tile:set_state(TileState.Normal)
          local recov = bn_assets.Recovery.new(player, 50)
          Field.spawn(recov, player:current_tile())
        end
      end

      for x = 1, 6, 1 do
        Field.tile_at(x, 2):set_state(TileState.Grass)
        if x == 2 or x == 5 then
          Field.tile_at(x, 1):set_state(TileState.Grass)
          Field.tile_at(x, 3):set_state(TileState.Grass)
        end
      end

      Field.shake(12, 40)
    end,

    charged_attack_func = function()
      local card_properties = CardProperties.from_package("BattleNetwork4.HiddenAbility.FireArm")
      card_properties.hit_flags = card_properties.hit_flags & Hit.NoCounter
      return Action.from_card(player, card_properties)
    end,

    calculate_card_charge_time_func = function(form, card_properties)
      if card_properties.element ~= Element.Fire then
        return nil
      end

      return 70
    end,

    charged_card_func = function()
      local card_properties = CardProperties.from_package("BattleNetwork4.HiddenAbility.FireArm")
      card_properties.hit_flags = card_properties.hit_flags & Hit.NoCounter
      card_properties.damage = 150

      return Action.from_card(player, card_properties)
    end,
  })
end
