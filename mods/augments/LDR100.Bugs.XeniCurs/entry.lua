local bn_assets = require("BattleNetwork.Assets")
local hurt = bn_assets.load_audio("hit_impact.ogg")
local TEXTURE = Resources.load_texture("hit.png")

---@param augment Augment
function augment_init(augment)
  local player = augment:owner()
  local component = player:create_component(Lifetime.CardSelectOpen)
  local curse = math.random(1, 500)

  player:boost_augment("BattleNetwork.Bugs.EmotionFlicker", 1)
  
  component.on_update_func = function()
    if player:health() > augment:level() then
      player:set_health(player:health() - augment:level())
    else
      player:set_health(1)
    end
    Resources.play_audio(hurt)
  end

  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

  defense_rule.filter_func = function(hit_props)
    curse = math.random(1, 500)
    if hit_props.damage >= 10 and curse <= augment:level() then
      local poison = HitProps.new(0, Hit.PoisonLDR | Hit.Drain | Hit.PierceInvis | Hit.RetainIntangible | Hit.NoCounter, Element.None)
      poison.status_durations[Hit.PoisonLDR] = 180
      player:hit(poison)

      local fx = Spell.new()
      fx:set_facing(player:facing())
      local anim = fx:animation()
      fx:set_texture(TEXTURE)
      fx:set_offset(0, -player:height()//2)
      anim:load("hit.animation")
      anim:set_state("DEFAULT")
      anim:on_complete(function()
        fx:erase()
      end)
      -- Spawn the visual artifact
      Field.spawn(fx, player:current_tile())
    end

    if hit_props.flags & Hit.XeniCurs ~= 0 then
      if player:team() ~= Team.Other then
        Field.find_players(function(ent)
          if ent:team() ~= player:team() and ent:hittable() and ent:get_augment("LDR100.augment.XeniLove") ~= nil then
            local recov = bn_assets.Recovery.new(ent, math.max(1, hit_props.damage*(ent:get_augment("LDR100.augment.XeniLove"):level()/100)))
            Field.spawn(recov, ent:current_tile())
          end
          return false
        end)
      else
        Field.find_players(function(ent)
          if ent:id() ~= player:id() and ent:hittable() and ent:get_augment("LDR100.augment.XeniLove") ~= nil then
            local recov = bn_assets.Recovery.new(ent, math.max(1, hit_props.damage*(ent:get_augment("LDR100.augment.XeniLove"):level()/100)))
            Field.spawn(recov, ent:current_tile())
          end
          return false
        end)
      end
    end

    return hit_props
  end
  player:add_defense_rule(defense_rule)

  augment.on_delete_func = function()
    player:boost_augment("BattleNetwork.Bugs.EmotionFlicker", -1)
    player:remove_defense_rule(defense_rule)
    component:eject()
  end
end