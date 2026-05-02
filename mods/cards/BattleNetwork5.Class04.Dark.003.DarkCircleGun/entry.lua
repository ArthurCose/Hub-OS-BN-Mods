function card_init(user, props)
  props.package_id = "BattleNetwork6.Class01.Standard.137.CircGun"


  if Player.from(user) ~= nil then
    user:boost_augment("BattleNetwork6.Bugs.CustomHPBug", 1)

    -- 20% Increased damage taken
    local damage_increase_prop = AuxProp.new()
        :require_hit_damage(Compare.GT, 0)
        :increase_hit_damage("DAMAGE / 5")

    user:add_aux_prop(damage_increase_prop)
  end

  return Action.from_card(user, props)
end
