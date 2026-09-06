---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.ai
local AiLib = require("dev.konstinople.library.ai")
local IteratorLib = AiLib.IteratorLib
---@type dev.konstinople.library.turn_based
local TurnBasedLib = require("dev.konstinople.library.turn_based")

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"

local THUNDER_TEXTURE = Resources.load_texture("thunder.png")
local THUNDER_SHADOW = Resources.load_texture("thunder_shadow.png")
local THUNDER_ANIM_PATH = "thunder.animation"
local THUNDER_SFX = bn_assets.load_audio("thunder.ogg")

local CURSOR_TEXTURE = Resources.load_texture("cursor.png")
local CURSOR_ANIM_PATH = "cursor.animation"
local CURSOR_SFX = bn_assets.load_audio("cursor_lockon.ogg")

local SLASH_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")
local SLASH_SFX = bn_assets.load_audio("sword.ogg")

local GHOST_COLOR = Color.new(255, 0, 255)

local turn_lock = TurnBasedLib.new_per_team_lock()

---@class _BattleNetwork6.DarkMechProps
---@field name string
---@field palette string
---@field health number
---@field attack number
---@field contact_damage number
---@field idle_time number
---@field attack_end_lag number
---@field thunder_h_frames number
---@field thunder_v_frames number
---@field para_level? number

---@type table<Rank, _BattleNetwork6.DarkMechProps>
local props_by_rank = {
  [Rank.V1] = {
    name = "DarkMech",
    palette = "v1.palette.png",
    health = 180,
    attack = 100,
    contact_damage = 50,
    idle_time = 34,
    attack_end_lag = 64,
    thunder_h_frames = 30,
    thunder_v_frames = 18,
  },
  [Rank.V2] = {
    name = "ElecMech",
    palette = "v2.palette.png",
    health = 240,
    attack = 120,
    contact_damage = 100,
    idle_time = 27,
    attack_end_lag = 60,
    thunder_h_frames = 29,
    thunder_v_frames = 17,
  },
  [Rank.V3] = {
    name = "DoomMech",
    palette = "v3.palette.png",
    health = 270,
    attack = 150,
    contact_damage = 150,
    idle_time = 22,
    attack_end_lag = 54,
    thunder_h_frames = 28,
    thunder_v_frames = 16,
  },
  [Rank.SP] = {
    name = "DarkMech",
    palette = "sp.palette.png",
    health = 300,
    attack = 180,
    contact_damage = 200,
    idle_time = 21,        -- unsure
    attack_end_lag = 46,   -- no idea
    thunder_h_frames = 27, -- really don't
    thunder_v_frames = 15, -- made this up
  },
  [Rank.Rare1] = {
    name = "RarDkMec",
    palette = "rare1.palette.png",
    health = 240,
    attack = 140,
    contact_damage = 150,
    idle_time = 27,
    attack_end_lag = 40,
    thunder_h_frames = 26,
    thunder_v_frames = 15,
    para_level = 2,
  },
  [Rank.Rare2] = {
    name = "RarDkMc2",
    palette = "rare2.palette.png",
    health = 300,
    attack = 200,
    contact_damage = 200,
    attack_end_lag = 36,
    idle_time = 14,
    thunder_h_frames = 20,
    thunder_v_frames = 12,
    para_level = 3,
  },
}

---@param character Entity
---@param delay number
local function create_idle_factory(character, delay)
  return function()
    local action = Action.new(character)
    action:set_lockout(ActionLockout.new_sequence())

    local remaining_time = delay
    local step = action:create_step()
    step.on_update_func = function()
      remaining_time = remaining_time - 1

      if remaining_time <= 0 then
        step:complete_step()
      end
    end

    return action
  end
end

local function create_move_factory(character)
  return function()
    return bn_assets.MobMoveAction.new(character, "MEDIUM", function()
      local current_tile = character:current_tile()
      local tiles = Field.find_tiles(function(tile)
        return character:can_move_to(tile) and tile ~= current_tile
      end)

      if #tiles == 0 then
        return
      end

      return tiles[math.random(#tiles)]
    end)
  end
end


---@param spell Entity
---@param enemies Entity[]
local function resolve_thunder_vertical_direction(spell, enemies)
  local current_tile = spell:current_tile()
  local enemy_tile = current_tile

  if #enemies > 0 then
    enemy_tile = enemies[1]:current_tile()
  end

  local y_diff = enemy_tile:y() - current_tile:y()

  if y_diff > 0 or (y_diff == 0 and math.random(2) == 1) then
    return Direction.Down
  else
    return Direction.Up
  end
end

---@param character Entity
---@param props _BattleNetwork6.DarkMechProps
local function create_thunder_spell(character, props)
  local team = character:team()

  local spell = Spell.new(team)
  spell:set_facing(character:facing())
  spell:set_texture(THUNDER_TEXTURE)
  spell:set_shadow(THUNDER_SHADOW)
  spell:set_elevation(28)

  local anim = spell:animation()
  anim:load(THUNDER_ANIM_PATH)
  anim:set_state("THUNDER_START")
  anim:set_playback(Playback.Loop)

  -- build hit props
  local hit_props = HitProps.new(
    10,
    Hit.Paralyze,
    Element.Elec,
    character:context()
  )

  if props.para_level then
    local duration = Hit.duration_for(Hit.Paralyze, props.para_level)
    hit_props.status_durations[Hit.Paralyze] = duration
  end

  spell:set_hit_props(hit_props)

  -- darkmech thunder logic
  local move_direction = spell:facing()
  local turned = false
  spell.on_update_func = function()
    spell:attack_tile()

    if spell:is_moving() then
      return
    end

    if not turned then
      local current_tile = spell:current_tile()
      local enemies = Field.find_nearest_characters(spell, function(c)
        return
            c:hittable() and
            not c:is_team(team) and
            c:id() ~= character:id() and
            c:current_tile():x() == current_tile:x()
      end)

      if #enemies > 0 then
        move_direction = resolve_thunder_vertical_direction(spell, enemies)
        turned = true
      end
    end

    local next_tile = spell:get_tile(move_direction, 1)

    while not next_tile or next_tile:is_edge() do
      if turned then
        -- already turned, start despawning
        spell.on_update_func = nil

        anim:set_state("THUNDER_END")
        anim:on_complete(function()
          spell:delete()
        end)

        break
      end

      -- turn to hit the nearest enemy
      local enemies = Field.find_nearest_characters(spell, function(c)
        return c:hittable() and not c:is_team(team) and c:id() ~= character:id()
      end)

      move_direction = resolve_thunder_vertical_direction(spell, enemies)
      turned = true
      next_tile = spell:get_tile(move_direction, 1)
    end

    if turned then
      spell:slide(next_tile, props.thunder_v_frames)
    else
      spell:slide(next_tile, props.thunder_h_frames)
    end
  end

  spell.on_collision_func = function(_, other)
    spell:delete()

    local particle = bn_assets.HitParticle.new("ELEC")
    particle:set_offset(
      math.random(-24, 24),
      math.random(-other:height(), 0)
    )

    Field.spawn(particle, spell:current_tile())
  end

  return spell
end

---@param character Entity
---@param props _BattleNetwork6.DarkMechProps
local function create_thunder_factory(character, props)
  return function()
    local action = Action.new(character, "THUNDER_ATTACK")

    action:on_anim_frame(5, function()
      Resources.play_audio(THUNDER_SFX)

      local tile = character:get_tile(character:facing(), 1)

      if tile then
        local spell = create_thunder_spell(character, props)
        Field.spawn(spell, tile)
      end
    end)

    return action
  end
end

---@param character Entity
---@param enemy Entity
local function optimal_slash_tile(character, enemy)
  local front_tile = enemy:get_tile(character:facing_away(), 1)
  local reserve_exclude_list = { character:id() }

  if front_tile and front_tile:is_walkable() and not front_tile:is_reserved(reserve_exclude_list) then
    return front_tile, character:facing()
  end

  local back_tile = enemy:get_tile(character:facing(), 1)

  if back_tile and back_tile:is_walkable() and not back_tile:is_reserved(reserve_exclude_list) then
    return back_tile, character:facing_away()
  end
end

---@param owner Entity
---@param state string
---@param tile Tile
---@param delay number
---@param color Color
local function create_ghost(owner, state, tile, delay, color)
  local ghost = Artifact.new()
  local sprite = ghost:sprite()
  sprite:set_texture(owner:texture())
  sprite:set_palette(owner:palette())

  local animation = ghost:animation()
  animation:load(ANIM_PATH)
  animation:set_state(state)

  local time = 0
  ghost.on_update_func = function()
    if TurnGauge.frozen() then
      return
    end

    sprite:set_visible((time // 2) % 2 == 0)
    sprite:set_color_mode(ColorMode.Multiply)
    sprite:set_color(color)

    time = time + 1

    if time == delay then
      ghost:slide(tile, 9)
    end
  end

  return ghost
end

---@param action Action
---@param state string
---@param tile_callback fun(): Tile?
local function create_movement_step(action, state, tile_callback)
  local entity = action:owner()

  local ghosts = {}

  local movement_step = action:create_step()
  movement_step.on_update_func = function()
    local tile = tile_callback()
    local current_tile = entity:current_tile()

    if not tile or not entity:can_move_to(tile) or tile == current_tile then
      movement_step:complete_step()
      return
    end

    -- spawn ghosts
    ghosts[#ghosts + 1] = create_ghost(entity, state, tile, 3, GHOST_COLOR)
    ghosts[#ghosts + 1] = create_ghost(entity, state, tile, 6, GHOST_COLOR)

    for i, ghost in ipairs(ghosts) do
      ghost:sprite():set_layer(i)
      ghost:set_facing(entity:facing())
      Field.spawn(ghost, current_tile)
    end

    ghosts[1].on_spawn_func = function()
      entity:enable_hitbox(false)
    end

    -- resolve movement time
    local dist = math.max(
      math.abs(tile:x() - current_tile:x()),
      math.abs(tile:y() - current_tile:y())
    )

    entity:slide(tile, dist * 2)

    movement_step.on_update_func = function()
      if not entity:is_moving() then
        movement_step:complete_step()

        entity:reveal()
        entity:enable_hitbox(true)
      end
    end
  end

  return function()
    entity:enable_hitbox(true)

    for _, ghost in ipairs(ghosts) do
      ghost:delete()
    end
  end
end

---@param character Entity
---@param props _BattleNetwork6.DarkMechProps
local function spawn_slash(character, props)
  Resources.play_audio(SLASH_SFX)

  local spawn_tile = character:get_tile(character:facing(), 1)

  if not spawn_tile then
    return
  end

  -- spawn spell
  local spell = Spell.new(character:team())
  spell:set_hit_props(
    HitProps.new(
      props.attack,
      Hit.Flinch | Hit.Flash,
      Element.Sword,
      character:context()
    )
  )
  spell:attack_tiles({
    spawn_tile,
    spawn_tile:get_tile(Direction.Up, 1),
    spawn_tile:get_tile(Direction.Down, 1),
  })
  Field.spawn(spell, spawn_tile)

  -- spawn visual
  local artifact = Artifact.new()
  artifact:set_facing(character:facing())
  artifact:set_texture(SLASH_TEXTURE)

  local anim = artifact:animation()
  anim:load(SLASH_ANIM_PATH)
  anim:set_state("WIDE")
  anim:on_complete(function()
    spell:delete()
    artifact:delete()
  end)

  Field.spawn(artifact, spawn_tile)
end

---@param character Entity
---@param props _BattleNetwork6.DarkMechProps
local function create_search_factory(character, props)
  return function()
    if not turn_lock:request_lock(character) then
      return
    end

    local enemies = Field.find_nearest_characters(character, function(c)
      if not c:hittable() or c:is_team(character) or c:remaining_status_time(Hit.Paralyze) == 0 then
        return false
      end

      return optimal_slash_tile(character, c) ~= nil
    end)

    if #enemies == 0 then
      turn_lock:unlock(character)
      return
    end

    local enemy = enemies[1]
    local tile, facing = optimal_slash_tile(character, enemy)

    -- create contact spell
    local contact_spell = Spell.new(character:team())
    contact_spell:set_hit_props(
      HitProps.new(
        props.contact_damage,
        Hit.Flinch | Hit.Flash,
        Element.None,
        character:context()
      )
    )

    Field.spawn(contact_spell, tile)

    -- create cursor visual
    local cursor = Spell.new()
    cursor:set_texture(CURSOR_TEXTURE)
    cursor:set_elevation(enemy:height() // 2)

    local cursor_anim = cursor:animation()
    cursor_anim:load(CURSOR_ANIM_PATH)
    cursor_anim:set_state("DEFAULT")
    cursor_anim:on_complete(function()
      cursor:delete()
    end)

    Resources.play_audio(CURSOR_SFX)

    Field.spawn(cursor, enemy:current_tile())

    -- reserve using the contact spell to create a shared reservation
    tile:reserve_for(contact_spell)

    -- build action
    local action = Action.new(character, "SWORD_ATTACK_START")
    action:set_lockout(ActionLockout.new_sequence())
    action:allow_auto_tile_reservation(false)

    action.can_move_to_func = function()
      return true
    end

    local anim = character:animation()

    -- wind up anim
    local windup_step = action:create_step()
    windup_step.on_update_func = function()
      windup_step.on_update_func = nil

      anim:on_complete(function()
        windup_step:complete_step()
      end)
    end

    -- moving to the tile
    local ghost_cleanup = create_movement_step(action, "SWORD_ATTACK_START", function()
      return tile
    end)

    -- attack
    local attack_step = action:create_step()
    attack_step.on_update_func = function()
      attack_step.on_update_func = function()
        contact_spell:attack_tile(character:current_tile())
      end

      ghost_cleanup()

      character:set_facing(facing)

      anim:set_state("SWORD_ATTACK")

      anim:on_frame(2, function()
        spawn_slash(character, props)
      end)

      anim:on_complete(function()
        attack_step:complete_step()
      end)
    end

    -- end lag
    local end_lag_step = action:create_step()
    local end_lag = props.attack_end_lag
    end_lag_step.on_update_func = function()
      contact_spell:attack_tile(character:current_tile())

      end_lag = end_lag - 1

      if end_lag <= 0 then
        end_lag_step:complete_step()
      end
    end

    -- returning to the original tile and cleanup
    local original_tile = character:current_tile()
    action.on_action_end_func = function()
      turn_lock:unlock(character)

      contact_spell:delete()
      ghost_cleanup()

      if character:deleted() then
        return
      end

      character:set_facing(original_tile:facing())

      if character:current_tile() == original_tile then
        return
      end

      local start_particle = bn_assets.MobMove.new("MEDIUM_START")
      start_particle:set_elevation(character:height() // 2)
      Field.spawn(start_particle, original_tile)

      local end_particle = bn_assets.MobMove.new("MEDIUM_END")
      end_particle:set_elevation(character:height() // 2)
      Field.spawn(end_particle, character:current_tile())

      original_tile:add_entity(character)
    end

    return action
  end
end

---@param character Entity
function character_init(character)
  local props = props_by_rank[character:rank()] or props_by_rank[Rank.V1]
  character:set_name(props.name)
  character:set_health(props.health)
  character:set_element(Element.Break)
  character:set_height(40)

  character:set_texture(TEXTURE)
  character:set_palette(props.palette)

  character:add_aux_prop(StandardEnemyAux.new())

  local animation = character:animation()
  animation:load(ANIM_PATH)
  animation:set_state("IDLE")

  character.on_idle_func = function()
    animation:set_state("IDLE")
  end

  local ai = AiLib.new_ai(character)

  local idle_factory = create_idle_factory(character, props.idle_time)
  local search_factory = create_search_factory(character, props)
  local move_factory = create_move_factory(character)
  local thunder_factory = create_thunder_factory(character, props)

  local plan = ai:create_plan()
  plan:set_action_iter_factory(function()
    return IteratorLib.chain(
      IteratorLib.take(1, move_factory),
      IteratorLib.take(1, idle_factory),

      IteratorLib.short_circuiting_chain(
        IteratorLib.take(1, search_factory),
        IteratorLib.take(1, idle_factory)
      ),

      IteratorLib.take(1, move_factory),
      IteratorLib.take(1, idle_factory),

      IteratorLib.short_circuiting_chain(
        IteratorLib.take(1, search_factory),
        IteratorLib.take(1, idle_factory)
      ),

      IteratorLib.take(1, thunder_factory)
    )
  end)
end
