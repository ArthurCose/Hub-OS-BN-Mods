local bn_assets = require("BattleNetwork.Assets")
local TEXTURE = Resources.load_texture("sleep.png")

local HEAL_INTERVAL = 10

local function spawn_alert(parent)
  local alert_artifact = Alert.new()
  alert_artifact:sprite():set_never_flip(true)

  local movement_offset = parent:movement_offset()
  alert_artifact:set_offset(movement_offset.x, movement_offset.y - parent:height())

  Field.spawn(alert_artifact, parent:current_tile())
end

function status_init(status)
  local entity = status:owner()

  local purp = Color.new(135, 0, 135)
  local black = Color.new(0, 0, 0)

  -- Flinch and Flash immune
  local immunities = Hit.Flinch | Hit.Flash
  local uber_armr = AuxProp.new():declare_immunity(immunities)
	entity:add_aux_prop(uber_armr)

  --Handling the overhead sprite
  local head = entity:create_node()
  head:set_texture(TEXTURE)
  head:set_offset(0, -entity:height())
  head:set_layer(-1)
  head:set_never_flip(true)
  -- recycling animator
  local anim = Animation.new()
  anim:load("sleep.animation")
	anim:set_state("DEFAULT")
	anim:set_playback(Playback.Loop)
  anim:apply(head)

  -- handle color
  local component = entity:create_component(Lifetime.ActiveBattle)
  local sprite = entity:sprite()
  local time = 32

  component.on_update_func = function()
    if entity:remaining_status_time(Hit.Flash) <= 0 and entity:remaining_status_time(Hit.Invincible) <= 0 then
    local progress = math.abs(time % 64 - 32) / 32
      time = time + 1
      
      sprite:set_color_mode(ColorMode.Add)

      local new_color = Color.mix(purp, black, progress)
      new_color.a = entity:color().a
      sprite:set_color(new_color)
    end
  end

  -- spawn_alert(entity) just so i have it incase I need it
  -- defense rule extend status and place fire on fire hit & to remove on aqua hit..
  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

  defense_rule.filter_func = function(hit_props)
    if hit_props.flags & Hit.Drain ~= 0 then
      return hit_props
    end

    if hit_props.damage >= 100 then
      local vuln_prop = AuxProp.new()
        :increase_hit_damage("DAMAGE / 2")
        :once()
      entity:add_aux_prop(vuln_prop)
      spawn_alert(entity)
      status:set_remaining_time(0)
    end

    -- remove flash from flags, we ignore flashing and flinching.
    hit_props.flags = hit_props.flags & ~Hit.Flash & ~Hit.Flinch

    return hit_props
  end
  entity:add_defense_rule(defense_rule)

  local heal_aux_prop = AuxProp.new()
        :require_interval(HEAL_INTERVAL)
        :recover_health(5)
    entity:add_aux_prop(heal_aux_prop)

  status.on_delete_func = function()
    component:eject()
    entity:sprite():remove_node(head)
    entity:remove_aux_prop(uber_armr)
    entity:remove_defense_rule(defense_rule)
    entity:remove_aux_prop(heal_aux_prop)
  end
end