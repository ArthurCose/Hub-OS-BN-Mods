local bn_assets = require("BattleNetwork.Assets")

---@param augment Augment
function augment_init(augment)
  local player = augment:owner()
  local attack = player:attack_level()
  local speed = player:rapid_level()
  local charge = player:charge_level()
  local cust = player:hand_size()

  player:boost_augment("BattleNetwork6.Program08.Shield", 1)
  player:boost_augment("BattleNetwork6.Program11.FloatShoes", 1)
  player:boost_augment("BattleNetwork6.Program12.AirShoes", 1)

  --- calculate stats to boost

  if attack < 5 then
    player:boost_augment("BattleNetwork6.Program35.Attack1", 5 - attack)
    attack = player:attack_level()
  end

  if attack < 5 then
    player:boost_attack_level(5 - attack)
  end

  if speed < 5 then
    player:boost_rapid_level(5 - speed)
  end

  if charge < 5 then
    player:boost_charge_level(5 - charge)
  end

  if cust < 8 then
    player:boost_hand_size(8 - cust)
  end

  -- Undershirt
  local aux_prop = AuxProp.new()
      :require_total_damage(Compare.GT, 0)
      :decrease_total_damage("DAMAGE - clamp(DAMAGE, 1, HEALTH - 1)")
  player:add_aux_prop(aux_prop)

  augment.on_delete_func = function()
    player:remove_aux_prop(aux_prop)
  end 
end