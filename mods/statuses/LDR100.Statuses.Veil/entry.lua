local TEXTURE = Resources.load_texture("icon.png")
local silv = Color.new(195, 195, 195)
local black = Color.new(0, 0, 0)

local cleanup_map = {}

---@param entity Entity
---@param level number
local function apply_effect(entity, level)
  local old_cleanup = cleanup_map[entity:id()]

  if old_cleanup then
    old_cleanup()
  end

  -- handle color
  local component = entity:create_component(Lifetime.Battle)
  local sprite = entity:sprite()
  local time = 32

  --Handling the overhead sprite
  local head = entity:create_node()
  head:set_texture(TEXTURE)
  head:set_never_flip(true)
  head:set_offset(0, -entity:height() - 3)
  head:set_layer(-1)
  -- recycling animator
  local anim = Animation.new()
  anim:load("icon.animation")
  anim:set_state("DEFAULT")
  anim:set_playback(Playback.Loop)
  anim:apply(head)

  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

  defense_rule.filter_func = function(hit_props)
    if hit_props.flags & Hit.Drain ~= 0 then
      return hit_props
    end

    local statuses = Hit.action_blockers() | Hit.mobility_blockers() | Hit.Confuse | Hit.Blind | Hit.Vine

    if hit_props.flags & statuses ~= 0 then
      hit_props.flags = hit_props.flags & ~statuses & ~Hit.Flinch | Hit.NoCounter
      if level == 4 then
        -- Regen damage taken? Min 60
        local reductionProp = AuxProp.new()
            :decrease_hit_damage("DAMAGE")
            :once()
        entity:add_aux_prop(reductionProp)
        entity:apply_status(Hit.RegenLDR, math.max(60, hit_props.damage))
      elseif level == 3 then
        -- 100% Reduction
        local reductionProp = AuxProp.new()
            :decrease_hit_damage("DAMAGE")
            :once()
        entity:add_aux_prop(reductionProp)
      elseif level == 2 then
        -- 50% Reduction
        local reductionProp = AuxProp.new()
            :decrease_hit_damage("DAMAGE / 2")
            :once()
        entity:add_aux_prop(reductionProp)
      elseif level == 1 then
        -- 20% Reduction
        local reductionProp = AuxProp.new()
            :decrease_hit_damage("DAMAGE / 5")
            :once()
        entity:add_aux_prop(reductionProp)
      end
      level = 0
    end

    if level == 1 then
      -- 10% Reduction
      local reductionProp = AuxProp.new()
          :decrease_hit_damage("DAMAGE / 10")
          :once()
      entity:add_aux_prop(reductionProp)
      level = 0
    end
    return hit_props
  end
  entity:add_defense_rule(defense_rule)

  local removed = false
  local function cleanup()
    if not removed then
      component:eject()
      entity:sprite():remove_node(head)
      entity:remove_defense_rule(defense_rule)
      cleanup_map[entity:id()] = nil
    end

    removed = true
  end

  local end_time = 0
  component.on_update_func = function()
    if entity:remaining_status_time(Hit.Flash) <= 0 and entity:remaining_status_time(Hit.Invincible) <= 0 then
      local progress = math.abs(time % 64 - 32) / 32
      time = time + 1

      sprite:set_color_mode(ColorMode.Add)

      local new_color = Color.mix(silv, black, progress)
      new_color.a = entity:color().a
      sprite:set_color(new_color)
    end

    if not TurnGauge.frozen() then end_time = end_time + 1 end

    if level <= 0 or end_time >= 600 then
      cleanup()
    end
  end

  cleanup_map[entity:id()] = cleanup
end

function status_init(status)
  local entity = status:owner()
  local level = status:remaining_time()

  apply_effect(entity, level)

  status:set_remaining_time(0)
end
