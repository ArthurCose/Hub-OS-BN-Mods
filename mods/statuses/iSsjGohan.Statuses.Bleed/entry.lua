local bn_assets = require("BattleNetwork.Assets")
local TEXTURE = Resources.load_texture("Blood.png")

function status_init(status)
  local entity = status:owner()

  local red = Color.new(255, 0, 0)
  local black = Color.new(0, 0, 0)
  local bleed = 1

  -- handle color
  local component = entity:create_component(Lifetime.ActiveBattle)
  local sprite = entity:sprite()
  local time = 32

  --Handling the overhead sprite
  local head = entity:create_node()
  head:set_texture(TEXTURE)
  head:set_never_flip(true)
  head:set_offset(0, -entity:height())
  head:set_layer(-1)
  -- recycling animator
  local anim = Animation.new()
  anim:load("Blood.animation")
  anim:set_state("DEFAULT")
  anim:set_playback(Playback.Loop)
  anim:apply(head)

  local function update_head()
    if bleed >= 3 then
      anim:set_state("3")
      anim:apply(head)
    elseif bleed >= 2 then
      anim:set_state("2")
      anim:apply(head)
    elseif bleed <= 1 then
      anim:set_state("DEFAULT")
      anim:apply(head)
    end
  end
  local bleed_timer = 0
  local rate_of_bleed = 12
  local moves = 0
  local entity_tile = entity:current_tile()
  component.on_update_func = function()
    local remaining_time = status:remaining_time()
    if entity:remaining_status_time(Hit.Flash) <= 0 and entity:remaining_status_time(Hit.Invincible) <= 0 then
      local progress = math.abs(time % 64 - 32) / 32
      time = time + 1

      sprite:set_color_mode(ColorMode.Add)

      local new_color = Color.mix(red, black, progress)
      new_color.a = entity:color().a
      sprite:set_color(new_color)
    end
    bleed_timer = bleed_timer + 1

    if bleed_timer == rate_of_bleed then
      bleed_timer = 0
      if entity:health() > 1 then
        entity:set_health(entity:health() - 1)
      else
        entity:set_health(1)
      end
    end

    if entity_tile ~= entity:current_tile() then
      moves = moves + 1
      if moves >= 3 then
        moves = 0
        if entity:health() > 10 then
          entity:set_health(entity:health() - 10)
        else
          entity:set_health(1)
        end
      end
    end
    entity_tile = entity:current_tile()
    update_head()

    if bleed > 4 then
      local extra_damage = remaining_time / 10
      if entity:health() > (120 + extra_damage) then
        entity:set_health(entity:health() - (120 + extra_damage))
      else
        entity:set_health(1)
      end

      bleed = 0
      status:set_remaining_time(0)
    end
  end

  -- spawn_alert(entity) just so i have it incase I need it
  -- defense rule extend status on sword hits above 70 damage
  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

  defense_rule.filter_func = function(hit_props)
    if ((hit_props.element == Element.Sword or hit_props.secondary_element == Element.Sword) and hit_props.damage >= 70)
        or hit_props.flags & Hit.BleedGohan ~= 0 then
      bleed = bleed + 1
      status:set_remaining_time((status:remaining_time() + 50))
    end

    return hit_props
  end
  entity:add_defense_rule(defense_rule)

  status.on_delete_func = function()
    component:eject()
    entity:sprite():remove_node(head)
    entity:remove_defense_rule(defense_rule)
  end
end
