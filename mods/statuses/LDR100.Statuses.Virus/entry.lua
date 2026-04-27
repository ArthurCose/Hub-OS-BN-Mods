local TEXT = Resources.load_texture("pois.png")

local TEXTURE = Resources.load_texture("icon.png")

local function spawn_poi(entity)
  local artifact = Artifact.new()
  artifact:set_texture(TEXT)
  artifact:set_facing(entity:facing())
  artifact:sprite():set_layer(-1)

  local anim = artifact:animation()
  anim:load("pois.animation")
  anim:set_state("DEFAULT")
  anim:on_complete(function()
    artifact:erase()
  end)
  artifact:sprite():set_never_flip(true)

  local movement_offset = entity:movement_offset()
  artifact:set_offset(movement_offset.x, movement_offset.y - entity:height())

  Field.spawn(artifact, entity:current_tile())
end

function status_init(status)
  local entity = status:owner()
  local vHealth = entity:health()
  local check = 0
  local diff = 0
  local mini = 0
  local popupCD = 0
  local timer = 0
  local mini_time = 0
  local flash_armr = nil

  local purp = Color.new(170, 90, 170)
  local black = Color.new(0, 0, 0)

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
  anim:load("icon.animation")
	anim:set_state("DEFAULT")	
	anim:set_playback(Playback.Loop)
  anim:apply(head)

  component.on_update_func = function()
    if entity:remaining_status_time(Hit.Flash) <= 0 and entity:remaining_status_time(Hit.Invincible) <= 0 then
      local progress = math.abs(time % 64 - 32) / 32
      time = time + 1

      sprite:set_color_mode(ColorMode.Add)

      local new_color = Color.mix(purp, black, progress)
      new_color.a = entity:color().a
      sprite:set_color(new_color)
    end

    -- Detect when the player gains HP
    if entity:health() > vHealth then
      -- Spawn a pop up to show that the heal cut is active
      if popupCD == 0 then
        spawn_poi(entity)
        popupCD = 60
      end
      -- Check the amount gain and if its 10 or more
      check = entity:health() - vHealth
      if check >= 10 then
        -- Find 60% of the difference
        diff = diff + math.floor(check * 0.6)
        -- Increase duration by amount x2 since it takes hp every 2 frames
        status:set_remaining_time(entity:remaining_status_time(Hit.VirusLDR) + diff*2)
      else
        mini = mini + check
        mini_time = 120
        status:set_remaining_time(entity:remaining_status_time(Hit.VirusLDR) + check)
      end
      vHealth = entity:health()
    end
    
    if diff > 0 then
      timer = timer + 1
      if timer >= 2 then
        -- Every 2 frames drop HP by 1
        entity:set_health(math.max(1, entity:health() - 1))
        diff = diff - 1
        timer = 0
        if not flash_armr then
          flash_armr = AuxProp.new():declare_immunity(Hit.Flash)
          entity:add_aux_prop(flash_armr)
        end
      end
    end

    if mini > 0 then
      if mini_time > 0 then mini_time = mini_time - 1 end
      if mini_time <= 0 then
        entity:set_health(math.max(1, entity:health() - math.floor(mini*0.6)))
        mini = 0
      end
      if not flash_armr then
        flash_armr = AuxProp.new():declare_immunity(Hit.Flash)
        entity:add_aux_prop(flash_armr)
      end
    end
    if mini > 0 or diff > 0 then 
      active = true
    else
      active = false
    end
    if not active and flash_armr then
      entity:remove_aux_prop(flash_armr)
      flash_armr = nil
    end

    -- Update vHealth every frame
    vHealth = entity:health()
    -- To stop pop up spam
    if popupCD > 0 then popupCD = popupCD - 1 end
  end

  -- spawn_alert(entity) just so i have it incase I need it
  -- defense rule extend status and place fire on fire hit & to remove on aqua hit..
  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

  defense_rule.filter_func = function(hit_props)
    if hit_props.flags & Hit.Drain ~= 0 and hit_props.flags & Hit.VirusLDR == 0 then
      return hit_props
    end

    if hit_props.flags & Hit.VirusLDR ~= 0 then
      if hit_props.damage > 0 then 
        diff = diff + math.max(5, hit_props.damage//5)
      end
      -- Max duration of the status can still be 2 turns
      status:set_remaining_time(math.max(1024, entity:remaining_status_time(Hit.VirusLDR) + 256))
    end

    return hit_props
  end
  entity:add_defense_rule(defense_rule)

  status.on_delete_func = function()
    component:eject()
    entity:remove_defense_rule(defense_rule)
    entity:sprite():remove_node(head)
    if flash_armr then
      entity:remove_aux_prop(flash_armr)
    end
  end
end