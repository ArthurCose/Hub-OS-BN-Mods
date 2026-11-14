local TEXTURE = "silence.png"

---@param status Status
function status_init(status)
  local entity = status:owner()

  --Handling the overhead sprite
  local head = entity:create_node()
  head:set_texture(TEXTURE)
  head:set_offset(0, -entity:height())
  head:set_layer(-1)
  head:set_never_flip(true)
  -- recycling animator
  local anim = Animation.new()
  anim:load("silence.animation")
  anim:set_state("DEFAULT")
  anim:set_playback(Playback.Loop)
  anim:apply(head)

  local component = entity:create_component(Lifetime.ActiveBattle)

  local anim_timer = 0
  component.on_update_func = function()
    anim:sync_time(anim_timer)
    anim:apply(head)
    anim_timer = anim_timer + 1
  end

  -- prevent cards from being deleted
  local card_aux_prop = AuxProp.new()
      :intercept_card(function(card)
        if not TurnGauge.frozen() then
          local return_component = entity:create_component(Lifetime.Scene)
          return_component.on_update_func = function()
            entity:insert_field_card(0, card)
            return_component:eject()
          end
        else
          return card
        end
      end)
  entity:add_aux_prop(card_aux_prop)

  --[[ prevent special from being used
  local spec_aux_prop = AuxProp.new()
    :require_action(ActionType.Special)
    :intercept_action(function(action)
      return nil
    end)
  entity:add_aux_prop(spec_aux_prop)
  ]]


  status.on_delete_func = function()
    component:eject()
    entity:sprite():remove_node(head)
    entity:remove_aux_prop(card_aux_prop)
    --entity:remove_aux_prop(spec_aux_prop)
  end
end
