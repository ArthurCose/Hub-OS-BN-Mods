local bn_assets = require("BattleNetwork.Assets")
local TEXTURE = Resources.load_texture("frost.png")

function status_init(status)
  local entity = status:owner()

  -- Immunity to Paralysis
  local para_armr = AuxProp.new():declare_immunity(Hit.Paralysis)
  entity:add_aux_prop(para_armr)

  local blue = Color.new(50, 50, 220)
  local black = Color.new(0, 0, 0)
  local freeze = 1

  -- handle color
  local component = entity:create_component(Lifetime.Battle)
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
  anim:load("frost.animation")
  anim:set_state("DEFAULT")
  anim:set_playback(Playback.Loop)
  anim:apply(head)

  local function update_head()
    if freeze >= 3 then
      anim:set_state("3")
      anim:apply(head)
    elseif freeze >= 2 then
      anim:set_state("2")
      anim:apply(head)
    elseif freeze <= 1 then
      anim:set_state("DEFAULT")
      anim:apply(head)
    end
  end

  local POP_PROPS = HitProps.new(50, Hit.Drain | Hit.NoCounter | Hit.PierceInvis | Hit.Freeze, Element.None)
  component.on_update_func = function()
    if entity:remaining_status_time(Hit.Flash) <= 0 and entity:remaining_status_time(Hit.Invincible) <= 0 then
      local progress = math.abs(time % 64 - 32) / 32
      time = time + 1

      sprite:set_color_mode(ColorMode.Add)

      local new_color = Color.mix(blue, black, progress)
      new_color.a = entity:color().a
      sprite:set_color(new_color)
    end

    update_head()

    if entity:current_tile():state() == TileState.Lava then
      entity:apply_status(Hit.Root, 90)
      if entity:has_defense(DefensePriority.Trap) then
        entity:remove_defense(DefensePriority.Trap)
      end
      entity:current_tile():set_state(TileState.Normal)
    end

    if freeze >= 4 then
      entity:hit(POP_PROPS)
      local hit_fx = bn_assets.HitParticle.new("AQUA", math.random(-10, 10), math.random(-10, 10) - entity:height() / 2)
      Field.spawn(hit_fx, entity:current_tile())
      freeze = 0
      status:set_remaining_time(0)
    end
  end

  -- spawn_alert(entity) just so i have it incase I need it
  -- defense rule extend status and place fire on fire hit & to remove on aqua hit..
  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

  defense_rule.filter_func = function(hit_props)
    if hit_props.flags & Hit.Drain ~= 0 and hit_props.flags & Hit.FrostLDR == 0 then
      return hit_props
    end

    if hit_props.element == Element.Aqua or hit_props.secondary_element == Element.Aqua or hit_props.damage >= 100 or hit_props.flags & Hit.FrostLDR ~= 0 then
      freeze = freeze + 1
      status:set_remaining_time(300)
    end

    if hit_props.element == Element.Aqua or hit_props.secondary_element == Element.Aqua then
      hit_props.flags = hit_props.flags & ~Hit.Flash
    end

    if hit_props.flags & Hit.Freeze ~= 0 then
      freeze = 1
      status:set_remaining_time(300)
    end

    if hit_props.element == Element.Elec or hit_props.secondary_element == Element.Elec then
      entity:apply_status(Hit.Confuse, 240)
      -- Weakens the next chip used by 50%
      local dmgDrop = AuxProp.new()
          :require_card_damage(Compare.GE, 1)
          :increase_card_multiplier(-0.5)
          :once()
      entity:add_aux_prop(dmgDrop)
      status:set_remaining_time(0)
    end

    return hit_props
  end
  entity:add_defense_rule(defense_rule)

  status.on_delete_func = function()
    component:eject()
    entity:remove_aux_prop(para_armr)
    entity:sprite():remove_node(head)
    entity:remove_defense_rule(defense_rule)
  end
end
