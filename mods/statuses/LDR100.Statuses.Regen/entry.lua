local HEAL_INTERVAL = 30

local pink = Color.new(255, 175, 200)
local black = Color.new(0, 0, 0)

local cleanup_map = {}

---@param entity Entity
---@param heal number
local function apply_effect(entity, heal)
  local old_cleanup = cleanup_map[entity:id()]

  if old_cleanup then
    old_cleanup()
  end

  local times = 20
  local amount = math.max(1, math.floor(heal // times))

  -- handle color
  local component = entity:create_component(Lifetime.ActiveBattle)
  local sprite = entity:sprite()
  local time = 32

  local heal_aux_prop = AuxProp.new()
      :require_interval(HEAL_INTERVAL)
      :recover_health(amount)
      :with_callback(function()
        times = times - 1
        heal = heal - amount
      end)
  entity:add_aux_prop(heal_aux_prop)

  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

  defense_rule.filter_func = function(hit_props)
    if hit_props.flags & Hit.Drain ~= 0 then
      return hit_props
    end

    if hit_props.damage >= 1 then
      local reductionProp = AuxProp.new()
          :decrease_hit_damage("DAMAGE / 4")
          :once()
      entity:add_aux_prop(reductionProp)
      local reduce = hit_props.damage // 4
      heal = heal - reduce
      if heal <= 0 then
        heal = 0
      else
        amount = math.max(1, heal // times)
      end
    end

    return hit_props
  end
  entity:add_defense_rule(defense_rule)

  local removed = false
  local function cleanup()
    if not removed then
      component:eject()
      entity:remove_aux_prop(heal_aux_prop)
      entity:remove_defense_rule(defense_rule)
      cleanup_map[entity:id()] = nil
    end

    removed = true
  end

  component.on_update_func = function()
    if entity:remaining_status_time(Hit.Flash) <= 0 and entity:remaining_status_time(Hit.Invincible) <= 0 then
      local progress = math.abs(time % 64 - 32) / 32
      time = time + 1

      sprite:set_color_mode(ColorMode.Add)

      local new_color = Color.mix(pink, black, progress)
      new_color.a = entity:color().a
      sprite:set_color(new_color)
    end

    if times <= 0 or heal <= 0 then
      cleanup()
    end
  end

  cleanup_map[entity:id()] = cleanup
end

function status_init(status)
  local entity = status:owner()
  local heal = status:remaining_time()

  apply_effect(entity, heal)

  status:set_remaining_time(0)
end
