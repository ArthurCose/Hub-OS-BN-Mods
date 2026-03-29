---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local THND_TEXTURE = Resources.load_texture("light.png")
local THND_ANIM = "light.animation"
local AUDIO_T = bn_assets.load_audio("roll_teleport.ogg")


---@param custom_state CustomTileState
function tile_state_init(custom_state)
  local tracked_auxprops = {}
  local tracked_def = {}

  custom_state.on_entity_enter_func = function(self, entity)
    if not Character.from(entity) and not Obstacle.from(entity) then
      return
    end

    if tracked_auxprops[entity:id()] and tracked_def[entity:id()] then
      -- already applied
      return
    end

    local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly) 
    defense_rule.filter_func = function(hit_props)
      if hit_props.flags & Hit.Drain ~= 0 then
        return hit_props
      end
      local statuses = Hit.Paralyze | Hit.Freeze | Hit.Root | Hit.Blind | Hit.Confuse | Hit.Bubble | Hit.PoisonLDR | Hit.BurnLDR | Hit.FrostLDR | Hit.ShockLDR | Hit.SleepLDR | Hit.InfestLDR

      if hit_props.flags & statuses ~= 0 then
        hit_props.flags = Hit.NoCounter
        local missing = (entity:max_health() - entity:health())//10
        entity:set_health(entity:health() + missing)
        entity:current_tile():set_state(TileState.Normal)
      end

      return hit_props
    end

    entity:add_defense_rule(defense_rule)  

    -- Heal on being flashing.
    local flash_heal = AuxProp.new()
      :require_statuses(Hit.Flash)
      :require_interval(10)
      :recover_health(1)
    entity:add_aux_prop(flash_heal)
    
    -- Shoot an assisting shot scaling with charge time.
    local pew_prop = AuxProp.new()
      :require_action(ActionType.Charged)
      :intercept_action(function(action)
        create_light(entity)
        return action
      end)
    entity:add_aux_prop(pew_prop)
	
    tracked_auxprops[entity:id()] = { flash_heal, pew_prop}
    tracked_def[entity:id()] = {defense_rule}
  end

  custom_state.on_entity_leave_func = function(self, entity)
    local aux_props = tracked_auxprops[entity:id()]
    local def_rule = tracked_def[entity:id()]

    if not aux_props then
      return
    end

    if entity:current_tile():state() == TileState.Sol then return end

    for _, aux_prop in ipairs(aux_props) do
      entity:remove_aux_prop(aux_prop)
    end

    for _, defs in ipairs(def_rule) do
      entity:remove_defense_rule(defs)
    end

    tracked_auxprops[entity:id()] = nil
    tracked_def[entity:id()] = nil
  end

  custom_state.on_replace_func = function(self, tile)
    for id in pairs(tracked_auxprops) do
      local entity = Field.get_entity(id)

      if not entity then
        tracked_auxprops[id] = nil
        goto continue
      end

      if entity:current_tile() == tile then
        local aux_props = tracked_auxprops[id]

        for _, aux_prop in ipairs(aux_props) do
          entity:remove_aux_prop(aux_prop)
        end

        tracked_auxprops[entity:id()] = nil
      end

      ::continue::
    end

    for id in pairs(tracked_def) do
      local entity = Field.get_entity(id)

      if not entity then
        tracked_def[id] = nil
        goto continue
      end

      if entity:current_tile() == tile then
        local def_props = tracked_def[id]

        for _, def_prop in ipairs(def_props) do
          entity:remove_defense_rule(def_prop)
        end

        tracked_def[entity:id()] = nil
      end

      ::continue::
    end
  end
end
  
function create_light(user)
  local spawn_tile = targeting(user) 
	local time = 0
	
	local spell = Spell.new(user:team())
	spell:set_facing(user:facing())
    local dmg = 2
    if user:calculate_charge_time() >= 25 and user:calculate_charge_time() < 70 then
      dmg = 5
    elseif user:calculate_charge_time() > 70 and user:calculate_charge_time() < 110 then
      dmg = 8
    elseif user:calculate_charge_time() >= 110 and user:calculate_charge_time() < 150 then
      dmg = 10
    elseif user:calculate_charge_time() >= 150 then
      dmg = 15
    end
    spell:set_hit_props(HitProps.new(dmg, Hit.PierceInvis | Hit.Drain, Element.None, user:context()))
    spell:set_texture(THND_TEXTURE)
    
    local spell_anim = spell:animation()
    spell_anim:load(THND_ANIM)
    spell_anim:set_state("DEFAULT")
    
	spell.on_update_func = function(self)
    if TurnGauge.frozen() == true then return end
		time = time + 1
		
		if time == 110 then
			spell:delete()
      elseif time >= 60 then
        if time % 10 == 0 then
          self:current_tile():attack_entities(self)
        end
      end
      if time == 60 then
        Resources.play_audio(AUDIO_T)
      end
	  end    
    -- spawn the spell
    Field.spawn(spell, spawn_tile)
end

function targeting(user)
  local tile

  local enemy_filter = function(character)
    return character:team() ~= user:team() and character:hittable()
  end

  if user:team() == Team.Other then
    enemy_filter = function(character)
      return character:id() ~= user:id() and character:hittable()
    end
  end

  local enemy_list = nil
  enemy_list = Field.find_nearest_characters(user, enemy_filter)
  if #enemy_list > 0 then tile = enemy_list[1]:current_tile() else tile = user:get_tile(user:facing(), 1) end

  if not tile then
      return nil
  end

  return tile
end