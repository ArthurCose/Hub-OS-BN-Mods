--- this is old code, don't use as a reference - konst

local idle

local BOUNCE_SFX = Resources.load_audio("cactikil_bounce.ogg")
local THROW_SFX = Resources.load_audio("cactikil_launch.ogg")

---@class _BattleNetwork5.Cactikil : Entity
---@field _damage number
---@field _requested_movement boolean
---@field _attacking boolean
---@field _random_idle_duration number
---@field _slide_duration number

---@param character Entity
local function create_substitute(character)
  local substitute = Obstacle.new(character:team())
  substitute:set_facing(character:facing())
  substitute:set_texture(character:texture())
  substitute:set_palette(character:palette() --[[@as string]])
  substitute:set_height(23)
  substitute:set_health(999)

  substitute:add_aux_prop(AuxProp.new():declare_immunity(~0))

  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

  defense_rule.filter_func = function(hit_props)
    hit_props.damage = 0
    hit_props.flags = Hit.Drain
    return hit_props
  end

  substitute:add_defense_rule(defense_rule)

  substitute.can_move_to_func = function()
    return false
  end

  substitute.on_update_func = function()
    if character:deleted() then
      Field.spawn(Explosion.new(), substitute:current_tile())
      substitute:erase()
    end
  end

  substitute.on_delete_func = function() end

  local anim = substitute:animation()
  anim:copy_from(character:animation())
  anim:set_state("HEADLESS")

  Field.spawn(substitute, character:current_tile())

  return substitute
end

---@param character _BattleNetwork5.Cactikil
local function create_hit_spell(character)
  local spell = Spell.new(character:team())
  spell:set_facing(character:facing())
  spell:sprite():set_layer(5)

  spell:set_hit_props(
    HitProps.new(
      character._damage,
      Hit.Flinch | Hit.Flash | Hit.PierceGuard,
      Element.Wood,
      character:context(),
      Drag.None
    )
  )

  spell.on_update_func = function()
    if character:deleted() then
      spell:erase()
    end
  end

  spell.can_move_to_func = function()
    return true
  end

  return spell
end

local function spawn_teleport_out_artifact(character)
  local artifact = Artifact.new()
  artifact:set_facing(character:facing())
  artifact:set_texture(Resources.load_texture("teleport.png"))

  artifact:load_animation("teleport.animation")
  local anim = artifact:animation()
  anim:set_state("SMALL_TELEPORT_FROM")
  anim:on_complete(function()
    artifact:erase()
  end)

  local char_offset = character:offset()
  local char_movement_offset = character:movement_offset()
  artifact:set_offset(char_offset.x + char_movement_offset.x, char_offset.y + char_movement_offset.y)

  Field.spawn(artifact, character:get_tile())
end

local function return_to_body(character, substitute, original_tile)
  local elevation = 125
  local velocity = 1

  character:set_elevation(elevation)
  character:current_tile():remove_entity(character)

  if substitute:deleted() then
    original_tile:add_entity(character)
  else
    substitute:current_tile():add_entity(character)
  end

  character._attacking = false
  character:enable_hitbox(false)

  local animation = character:animation()
  animation:set_state("HEAD")
  animation:set_playback(Playback.Loop)

  character.on_update_func = function()
    elevation = elevation - velocity
    velocity = velocity + 1
    character:set_elevation(elevation)

    if elevation < 25 then
      character:enable_hitbox(true)
      character:set_elevation(0)
      idle(character)
      substitute:hide()
      substitute:erase()
    end
  end
end

---@param character _BattleNetwork5.Cactikil
local function begin_rolling(character)
  local animation = character:animation()
  character._attacking = true
  character._requested_movement = false

  local substitute = create_substitute(character)
  local substitute_id = substitute:id()
  local spell = create_hit_spell(character)
  local counter = 0

  substitute.on_spawn_func = function()
    animation:set_state("ROLLIN")
    animation:set_playback(Playback.Loop)
    character:show_shadow(true)
  end

  local original_tile = character:current_tile()

  local function complete()
    -- swapping the update_func to delay by one frame as
    -- the head is still moving and needs a frame to stop
    character.on_update_func = function()
      spawn_teleport_out_artifact(character)

      character:set_offset(0, 0)
      spell:erase()
      character:enable_sharing_tile(false)
      character:show_shadow(false)

      return_to_body(character, substitute, original_tile)
    end
  end

  local start_tile = character:get_tile(character:facing(), 1)

  if not start_tile then
    complete()
    return
  end

  Field.spawn(spell, start_tile)
  spell.on_spawn_func = function()
    start_tile:add_entity(character)
    character:enable_sharing_tile(true)
  end

  character.on_update_func = function()
    character._requested_movement = false

    if counter == 1 then
      character:reveal()
    end

    counter = counter + 1

    if counter < 2 then
      return
    end

    local slide_time = character._slide_duration

    local wrapped_counter = (counter) % slide_time
    local current_tile = character:current_tile()

    character:set_elevation(40 * math.sin(math.pi * wrapped_counter / slide_time) * 0.5)
    current_tile:attack_entities(spell)

    spell:get_tile():remove_entity(spell)
    current_tile:add_entity(spell)

    if #current_tile:find_obstacles(function(o) return o:id() ~= substitute_id and not o:sharing_tile() end) > 0 then
      complete()
      return
    end

    if character:is_moving() then
      return
    end

    if not current_tile:is_walkable() then
      complete()
      return
    end

    local dest_tile = character:get_tile(character:facing(), 1)

    if dest_tile == nil then
      complete()
      return
    end

    character._requested_movement = true
    character:slide(dest_tile, slide_time, function()
      Resources.play_audio(BOUNCE_SFX)
    end)
  end
end

---@param character _BattleNetwork5.Cactikil
local function begin_attack(character)
  local action = Action.new(character, "ATTACK")

  action.on_execute_func = function()
    character:set_counterable(true)
  end

  action.on_action_end_func = function()
    character:set_counterable(false)
    Resources.play_audio(THROW_SFX)
    begin_rolling(character)
  end

  character.on_update_func = function()
  end
  character:queue_action(action)
end

---@param character _BattleNetwork5.Cactikil
idle = function(character)
  local animation = character:animation()

  animation:set_state("IDLE")
  animation:set_playback(Playback.Loop)


  local remaining_ticks = 32 + math.random(character._random_idle_duration)

  character.on_update_func = function()
    remaining_ticks = remaining_ticks - 1

    if remaining_ticks == 0 then
      begin_attack(character)
    end
  end
end

---@param character _BattleNetwork5.Cactikil
local function character_init(character)
  character:set_height(42)
  character:set_element(Element.Wood)

  character._attacking = false
  character._damage = 20
  character:set_texture(Resources.load_texture("battle.greyscaled.png"))
  character:load_animation("battle.animation")
  character:animation():set_state("INIT")
  character:set_shadow(Shadow.Small)
  character:show_shadow(false)

  character:add_aux_prop(StandardEnemyAux.new())

  character.can_move_to_func = function(tile)
    if character._attacking then
      return character._requested_movement or character:is_moving()
    end

    if not tile:is_walkable() or tile:team() ~= character:team() then
      return false
    end

    local has_character = false

    tile:find_entities(function(c)
      if Character.from(c) or Obstacle.from(c) then
        has_character = true
      end
      return false
    end)

    return not has_character
  end

  character.on_battle_start_func = function()
    idle(character)
  end
end

return character_init
