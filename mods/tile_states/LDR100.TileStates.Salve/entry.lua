local bn_assets = require("BattleNetwork.Assets")

local HEAL_INTERVAL = 6
local HEAL = bn_assets.load_texture("recover.png")
local HEAL_ANIM = bn_assets.fetch_animation_path("recover.animation")
local R_AUDIO = bn_assets.load_audio("recover.ogg")

---@param custom_state CustomTileState
function tile_state_init(custom_state)
  local tracked_auxprops = {}

  custom_state.on_entity_enter_func = function(self, entity)
    if not Character.from(entity) and not Obstacle.from(entity) then
      return
    end

    if tracked_auxprops[entity:id()] then
      -- already applied
      return
    end
  
    local max = entity:max_health()//20

    local poison_prop = AuxProp.new()
      :require_negative_tile_interaction()
	    :require_total_damage(Compare.GE, 10)
      :drain_health(max)
        :with_callback(function()  
          entity:apply_status(Hit.PoisonLDR, 450)
          if entity:current_tile():get_tile(Direction.Up, 1):is_walkable() then   
            entity:current_tile():get_tile(Direction.Up, 1):set_state(TileState.Poison)
          end
          if entity:current_tile():get_tile(Direction.Down, 1):is_walkable() then   
            entity:current_tile():get_tile(Direction.Down, 1):set_state(TileState.Poison)
          end
          if entity:current_tile():get_tile(Direction.Left, 1):is_walkable() then   
            entity:current_tile():get_tile(Direction.Left, 1):set_state(TileState.Poison)
          end
          if entity:current_tile():get_tile(Direction.Right, 1):is_walkable() then   
            entity:current_tile():get_tile(Direction.Right, 1):set_state(TileState.Poison)
          end
        end)
    entity:add_aux_prop(poison_prop)

    local lose_panel_prop = AuxProp.new()
      :require_hit_damage(Compare.GE, 10)
      :with_callback(function()
        entity:current_tile():set_state(TileState.Poison)
      end)
    entity:add_aux_prop(lose_panel_prop)

    local damg_heal_prop = AuxProp.new()
      :require_card_damage(Compare.GE, 50)
      :require_action(ActionType.Card)
      :intercept_action(function(action)
        local heal = math.floor(action:copy_card_properties().damage//3)
        create_artifact(entity)
        entity:set_health(entity:health() + heal)
        return action
      end)
		entity:add_aux_prop(damg_heal_prop)

	  local regen_aux_prop = AuxProp.new()
      :require_interval(HEAL_INTERVAL)
      :recover_health(1)
    entity:add_aux_prop(regen_aux_prop)

    tracked_auxprops[entity:id()] = { lose_panel_prop, poison_prop, damg_heal_prop, regen_aux_prop }
  end

  custom_state.on_entity_leave_func = function(self, entity)
    local aux_props = tracked_auxprops[entity:id()]

    if not aux_props then
      return
    end

    if entity:current_tile():state() == TileState.SalveLDR then
      -- no need to remove aux props
      return
    end

    for _, aux_prop in ipairs(aux_props) do
      entity:remove_aux_prop(aux_prop)
    end

    tracked_auxprops[entity:id()] = nil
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
  end
end

function create_artifact(entity)
    local artifact = Artifact.new()
    artifact:set_texture(HEAL)
    artifact:set_facing(entity:facing())
    artifact:sprite():set_layer(-1)

    local anim = artifact:animation()
    anim:load(HEAL_ANIM)
    anim:set_state("DEFAULT")
    anim:on_complete(function()
        artifact:erase()
    end)	
	Resources.play_audio(R_AUDIO)

  Field.spawn(artifact, entity:current_tile())
end