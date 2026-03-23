---@param augment Augment
function augment_init(augment)
  local player = augment:owner()
  local component = player:create_component(Lifetime.ActiveBattle)
  local time = 0

  component.on_update_func = function()
    time = time + 1

    -- Level 1: 10 frames, Level 2: 6 frames, Level 3+: 3 frames
    local rate
    if augment:level() == 1 then
      rate = 10
    elseif augment:level() == 2 then
      rate = 6
    else
      rate = 3  -- Level 3 and above
    end

    if time % rate ~= 0 then
      return
    end

    player:add_aux_prop(
      AuxProp.new()
      :require_projected_health("HEALTH - DAMAGE", Compare.GT, 1)
      :drain_health(1)
      :once()
    )
  end

  player:boost_augment("BattleNetwork.Bugs.EmotionFlicker", 1)

  augment.on_delete_func = function()
    player:boost_augment("BattleNetwork.Bugs.EmotionFlicker", -1)
    component:eject()
  end
end
