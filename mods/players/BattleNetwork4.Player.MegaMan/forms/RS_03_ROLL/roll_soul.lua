local bn_assets = require("BattleNetwork.Assets")

local ROLL_ARROW_TEXTURE = bn_assets.load_texture("roll_arrow.png")
local ROLL_ARROW_HIT_TEXTURE = bn_assets.load_texture("roll_arrow_hit.png")
local ROLL_ARROW_ANIM_PATH = bn_assets.fetch_animation_path("roll_arrow.animation")
local ROLL_ARROW_HIT_ANIM_PATH = bn_assets.fetch_animation_path("roll_arrow_hit.animation")
local ROLL_ARROW_SFX = bn_assets.load_audio("roll_arrow.ogg")

---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()

  soul_manager:create_form({
    element = Element.Aqua,
    required_element = Element.None,
    require_recover = true,
    folder_path = _folder_path,

    on_activate_func = function()
      local self_heal = AuxProp.new()
          :require_action(ActionType.Card)
          :intercept_action(function(action)
            local props = action:copy_card_properties()

            if props.time_freeze ~= true then
              local recov = bn_assets.Recovery.new(
                player,
                math.min(50, player:health() + math.floor(player:max_health() * 0.1))
              )

              Field.spawn(recov, player:current_tile())
            end

            return action
          end)

      return function()
        player:remove_aux_prop(self_heal)
      end
    end,

    charged_attack_func = function()
      local action = Action.new(player, "CHARACTER_SPECIAL")

      action:set_lockout(ActionLockout.new_animation())

      action.on_execute_func = function(self, user)
        Resources.play_audio(ROLL_ARROW_SFX)

        local facing = user:facing()

        local do_attack = function()
          local spawn_tile = user:get_tile(facing, 1)
          if not spawn_tile then return end

          local spell = Spell.new(user:team())
          local direction = facing

          spell:set_facing(facing)
          spell:set_texture(ROLL_ARROW_TEXTURE)

          spell:set_elevation(27)
          spell:set_offset(-15, 0)

          local spell_anim = spell:animation()
          spell_anim:load(ROLL_ARROW_ANIM_PATH)
          spell_anim:set_state("DEFAULT")

          local hit_props = HitProps.new(
            30,
            Hit.Flinch | Hit.Flash,
            Element.None,
            user:context(),
            Drag.None
          )

          spell:set_hit_props(hit_props)

          spell.on_update_func = function(self)
            local tile = self:current_tile()

            tile:attack_entities(self)

            if self:is_sliding() then return end

            if tile:is_edge() then
              self:erase()
              return
            end

            local dest = self:get_tile(direction, 1)

            self:slide(dest, 5)
          end

          spell.on_attack_func = function(self, other)
            if Character.from(other) == nil and Player.from(other) == nil then return end

            for i = 1, #other:field_cards(), 1 do
              other:remove_field_card(i)
            end
          end

          spell.on_collision_func = function(self, other)
            local fx = Artifact.new()
            fx:set_texture(ROLL_ARROW_HIT_TEXTURE)

            local fx_anim = fx:animation()
            fx_anim:load(ROLL_ARROW_HIT_ANIM_PATH)
            fx_anim:set_state("DEFAULT")
            fx_anim:on_complete(function()
              fx:erase()
            end)

            fx:set_offset(math.random(-12, 12), math.random(-8, 8))

            Field.spawn(fx, other:current_tile())

            self:erase()
          end

          spell:set_tile_highlight(Highlight.Solid)

          Field.spawn(spell, spawn_tile)
        end

        self:on_anim_frame(2, do_attack)
      end

      return action
    end
  })
end
