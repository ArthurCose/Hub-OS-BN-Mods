local bn_assets = require("BattleNetwork.Assets")

local HIT_TEXTURE = bn_assets.load_texture("bn6_hit_effects.png")
local HIT_ANIMATION_PATH = bn_assets.fetch_animation_path("bn6_hit_effects.animation")

local AUDIO = bn_assets.load_audio("panelthrow.ogg")
local TEXTURE = bn_assets.load_texture("bn6_kunai.png")
local SPELL_ANIM_PATH = bn_assets.fetch_animation_path("bn6_kunai.animation")

local function try_hit(entity)
  if not entity:hittable() then return end
  if entity:intangible() then return end
  if entity:ignoring_negative_tile_effects() then return end
  if entity:element() == Element.Break then return end
  
  local props = HitProps.new(5, Hit.Impact, Element.None)

  local tile = entity:current_tile()

  local spell = Spell.new(Team.Other)

  spell:set_hit_props(props)

  spell.on_update_func = function(self)
    self:attack_tile()
  end

  spell.on_attack_func = function(self, other)
	  if other:is_dragged() then
		  local dmg = math.floor(other:max_health() * 0.03)
		  local drain_aux = AuxProp.new()
			  :immediate()
			  :drain_health(dmg)
		  other:add_aux_prop(drain_aux)	
      local hit_fx = bn_assets.HitParticle.new("BLOOD", math.random(-10, 10), math.random(-10, 10) - entity:height()/2)
      Field.spawn(hit_fx, tile)
	  end
  end

  spell.on_collision_func = function(self, other)
    local hit_fx = bn_assets.HitParticle.new("PEASHOT", math.random(-10, 10), math.random(-10, 10) - entity:height()/2)
    Field.spawn(hit_fx, tile)
  end

  Field.spawn(spell, tile)
end

---@param custom_state CustomTileState
function tile_state_init(custom_state)
  local tracked_auxprops = {}

  custom_state.on_entity_enter_func = function(self, entity)
    if not Character.from(entity) and not Obstacle.from(entity) then
      return
    end

    try_hit(entity)

    if tracked_auxprops[entity:id()] then
      -- already applied
      return
    end
		
	local wind_spread = AuxProp.new()
    :require_hit_element(Element.Wind)
    :require_hit_damage(Compare.GE, 1)
    :with_callback(function()
      create_attack(entity, entity:current_tile(), true)
      create_attack(entity, entity:get_tile(entity:facing_away(), 1), false)
      create_attack(entity, entity:get_tile(entity:facing(), 1), false)
      create_attack(entity, entity:get_tile(Direction.Up, 1), false)
      create_attack(entity, entity:get_tile(Direction.Down, 1), false)
      entity:current_tile():set_state(TileState.Normal)
    end)
  entity:add_aux_prop(wind_spread)

  local break_spread = AuxProp.new()
    :require_hit_element(Element.Break)
    :require_hit_damage(Compare.GE, 1)
    :with_callback(function()
      entity:get_tile(Direction.Up, 1):set_state(TileState.SpikesLDR)
      entity:get_tile(Direction.Down, 1):set_state(TileState.SpikesLDR)
    end)
  entity:add_aux_prop(break_spread)

    tracked_auxprops[entity:id()] = { wind_spread, break_spread}
  end

  custom_state.on_entity_leave_func = function(self, entity)
    local aux_props = tracked_auxprops[entity:id()]

    if not aux_props then
      return
    end

    if entity:current_tile():state() == TileState.SpikesLDR then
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

function create_attack(user, spawn_tile, main)
  if spawn_tile:team() ~= user:team() or spawn_tile:is_edge() then return end
	local spell = Spell.new(Team.Other)

	local hits = 4
  if not main then hits = 2 end
	spell:set_facing(user:facing())
	spell:set_tile_highlight(Highlight.Solid)
	spell:set_texture(TEXTURE)
	spell:sprite():set_layer(-1)

  local props = HitProps.new(5, Hit.Flinch, Element.None)

	local do_once = true
	spell.on_update_func = function(self)
		if do_once then
			local anim = spell:animation()
			anim:load(SPELL_ANIM_PATH)
			anim:set_state("SPIN")

			spell:set_hit_props(props)
			anim:apply(spell:sprite())

			anim:set_playback(Playback.Loop)

			anim:on_complete(function()
				if hits > 1 then
					hits = hits - 1
					local hitbox = Hitbox.new(spell:team())
					hitbox:set_hit_props(spell:copy_hit_props())
					Field.spawn(hitbox, spell:current_tile())
				else
					spell:erase()
				end
			end)
			do_once = false
		end
		self:current_tile():attack_entities(self)
	end
	
	spell.on_spawn_func = function(self)
    if main and self:current_tile():state(TileState.SpikesLDR) then
      self:current_tile():set_state(TileState.Normal)
    end
	end

	spell.on_attack_func = function(self, other)
    if other:health() >= math.floor(other:max_health() * 0.01) then
      other:set_health(other:health() - math.floor(other:max_health() * 0.01))
    else
      other:set_health(1)
    end
  end

	spell.on_delete_func = function(self)
		self:erase()
	end

	-- Tornado cannot move. It only spawns.
	spell.can_move_to_func = function(tile) return false end

	Resources.play_audio(AUDIO)

	Field.spawn(spell, spawn_tile)
end
