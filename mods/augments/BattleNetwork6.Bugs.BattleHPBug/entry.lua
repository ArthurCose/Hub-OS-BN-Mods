---@param augment Augment
function augment_init(augment)
  local player = augment:owner()
  local component = player:create_component(Lifetime.ActiveBattle)
  local time = 0

  component.on_update_func = function()
    time = time + 1

    -- [40, 10], changes at a rate of 5 frames per level
    local rate = math.max(45 - augment:level() * 5, 10)

    if time % rate ~= 0 then
      return
    end

    local health = player:health()
    if health > 1 then
      player:set_health(health - 1)
    end
  end

  player:boost_augment("BattleNetwork.Bugs.EmotionFlicker", 1)

  augment.on_delete_func = function()
    player:boost_augment("BattleNetwork.Bugs.EmotionFlicker", -1)
    component:eject()
  end
end
