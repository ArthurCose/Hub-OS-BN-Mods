---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork6.Libraries.CubesAndBoulders
local CubesAndBouldersLib = require("BattleNetwork6.Libraries.CubesAndBoulders")
---@type dev.konstinople.library.ai
local Ai = require("dev.konstinople.library.ai")
local IteratorLib = Ai.IteratorLib

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local PALETTE = Resources.load_texture("battle.palette.png")
local ANIM_PATH = "battle.animation"

local SLASH_TEXTURE = bn_assets.load_texture("colonel_slashes.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("colonel_slashes.animation")
local SLASH_SFX = bn_assets.load_audio("cross_slash.ogg")

local CUBE_TEXTURE = Resources.load_texture("cube.png")
local CUBE_ANIM_PATH = "cube.animation"
local CUBE_SHADOW = Resources.load_texture("cube_shadow.png")
local CUBE_LAND_SFX = bn_assets.load_audio("golmhit_high.ogg")

local SOLDIER_TEXTURE = Resources.load_texture("soldier.png")
local SOLDIER_ANIM_PATH = "soldier.animation"

local SOLDIER_SLASH_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SOLDIER_SLASH_ANIM_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")
local SWORD_SFX = bn_assets.load_audio("sword.ogg")

local VULCAN_IMPACT_TEXTURE = bn_assets.load_texture("vulcan_impact.png")
local VULCAN_IMPACT_ANIM_PATH = bn_assets.fetch_animation_path("vulcan_impact.animation")
local RIFLE_SFX = bn_assets.load_audio("vulcan.ogg")

---@generic T
---@param t table<Rank, T>
---@return table<Rank, T>
local function apply_bn5_ranks(t)
  t[Rank.Alpha] = t[Rank.V2]
  t[Rank.Beta]  = t[Rank.V3]
  t[Rank.Omega] = t[Rank.SP]
  return t
end

---@class _BattleNetwork5.Colonel.Props
---@field health number
---@field idle_time number
---@field contact_damage number
---@field divide_damage number
---@field divides number
---@field divide_wind_up number
---@field cannon_damage number
---@field soldier_damage number
---@field rain_damage number?
---@field cube_damage number?
---@field max_cubes number

---@type table<Rank, _BattleNetwork5.Colonel.Props>
local RANK_TO_PROPS = apply_bn5_ranks({
  [Rank.V1] = {
    health = 400,
    idle_time = 42,
    contact_damage = 30,
    divide_damage = 20,
    divides = 1,
    divide_wind_up = 24,
    cannon_damage = 20,
    soldier_damage = 5,
    max_cubes = 0,
  },
  -- dark colonel
  [Rank.V2] = {
    health = 1200,
    idle_time = 32,
    contact_damage = 50,
    divide_damage = 120,
    divides = 2,
    cannon_damage = 160,
    divide_wind_up = 20,
    soldier_damage = 30,
    rain_damage = 50,
    cube_damage = 60,
    max_cubes = 1,
  },
  [Rank.V3] = {
    health = 1800,
    idle_time = 27, -- unknown
    contact_damage = 100,
    divide_damage = 140,
    divides = 3,
    divide_wind_up = 17, -- unknown
    cannon_damage = 180,
    soldier_damage = 40,
    rain_damage = 60,
    cube_damage = 90,
    max_cubes = 2,
  },
  [Rank.SP] = {
    health = 2000,
    idle_time = 22,
    contact_damage = 200,
    divide_damage = 200,
    divides = 3,
    divide_wind_up = 14,
    cannon_damage = 240,
    soldier_damage = 50,
    rain_damage = 75,
    cube_damage = 150,
    max_cubes = 2,
  },
})

---@param character Entity
local function discombobulated(character)
  return character:remaining_status_time(Hit.Blind) > 0 or
      character:remaining_status_time(Hit.Confuse) > 0
end

---@param character Entity
local function create_is_ahead_test(character)
  local current_tile = character:current_tile()

  if character:facing() == Direction.Left then
    return function(o)
      local tile = o:current_tile()
      return tile:x() < current_tile:x()
    end
  else
    return function(o)
      local tile = o:current_tile()
      return tile:x() > current_tile:x()
    end
  end
end

---@param character Entity
local function has_enemies_directly_ahead(character)
  local is_ahead = create_is_ahead_test(character)
  local current_tile = character:current_tile()
  local enemies_ahead = false

  Field.find_characters(function(o)
    if
        o:hittable() and
        not o:is_team(character:team()) and
        is_ahead(o) and
        o:current_tile():y() == current_tile:y()
    then
      enemies_ahead = true
    end
    return false
  end)

  return enemies_ahead
end

---@param entity Entity
---@param end_idle_duration number
---@param select_tile fun(): Tile?
local function create_move_factory(entity, end_idle_duration, select_tile)
  return function()
    local tile = select_tile()

    if not tile then
      return
    end

    local action = Action.new(entity)
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
      entity:queue_default_player_movement(tile)
    end

    local move_step = action:create_step()
    move_step.on_update_func = function()
      entity:set_facing(entity:current_tile():facing())

      if not entity:is_moving() then
        move_step:complete_step()

        local animation = entity:animation()
        animation:set_state("CHARACTER_IDLE")
        animation:set_playback(Playback.Loop)
      end
    end

    local idle_time = 0

    local idle_wait_step = action:create_step()
    idle_wait_step.on_update_func = function(self)
      entity:set_facing(entity:current_tile():facing())
      idle_time = idle_time + 1

      if idle_time >= end_idle_duration then
        self:complete_step()
      end
    end

    return action
  end
end

---@param entity Entity
---@param end_idle_duration number
local function create_random_movement_factory(entity, end_idle_duration)
  return create_move_factory(entity, end_idle_duration, function()
    return Ai.pick_same_team_tile(entity)
  end)
end

---@param entity Entity
---@param end_idle_duration number
local function create_same_row_movement_factory(entity, end_idle_duration)
  return create_move_factory(entity, end_idle_duration, function()
    return Ai.pick_same_row_tile(entity)
  end)
end

---@param entity Entity
---@param end_idle_duration number
local function create_front_row_movement_factory(entity, end_idle_duration)
  return create_move_factory(entity, end_idle_duration, function()
    local enemies = Field.find_characters(function(e)
      return e:hittable() and not e:is_team(entity)
    end)

    local tiles = {}

    for _, enemy in ipairs(enemies) do
      local facing = enemy:facing()

      local i = 1
      while true do
        local tile = enemy:get_tile(facing, i)

        if not tile then
          break
        end

        if entity:can_move_to(tile) then
          if tile ~= entity:current_tile() then
            tiles[#tiles + 1] = tile
          end

          break
        end

        i = i + 1
      end
    end

    if #tiles > 0 then
      return tiles[math.random(#tiles)]
    end
  end)
end

---@param entity Entity
---@param damage number
local function create_cannon_factory(entity, damage)
  local card = CardProperties.from_package("BattleNetwork6.Class01.Standard.012")
  card.damage = damage

  return function()
    if not has_enemies_directly_ahead(entity) then
      return
    end

    return Action.from_card(entity, card)
  end
end

---@param entity Entity
local function nearest_enemy_ahead(entity)
  local is_ahead = create_is_ahead_test(entity)
  local enemies = Field.find_characters(function(c)
    return not entity:is_team(c) and entity:hittable() and is_ahead(c)
  end)

  return enemies[1]
end

local SLASHES = {
  {
    state = "SLASH_DOWN_RIGHT",
    x_offsets = { 0, 1, 2 },
  },
  {
    state = "SLASH_UP_RIGHT",
    x_offsets = { 2, 1, 0 },
  },
  {
    state = "SLASH_V",
    x_offsets = { 0, 1, 0 },
  },
}

---@param x_multi number
---@param enemy_tile Tile
---@return string?, Tile[]?
local function resolve_slash(x_multi, enemy_tile)
  -- resolve position within x_offsets
  local start_i = math.max(enemy_tile:y(), 1)

  local tile_below = enemy_tile:get_tile(Direction.Down, 1)
  local has_tile_below = tile_below and not tile_below:is_edge()

  if not has_tile_below then
    start_i = 3
  else
    start_i = math.min(start_i, 2)
  end

  -- resolve slashes
  local viable_slashes = {}

  for _, slash in ipairs(SLASHES) do
    local left = enemy_tile:x() - slash.x_offsets[start_i] * x_multi
    local top = enemy_tile:y() - start_i

    local tiles = {}

    for i = 1, 3 do
      local x = left + slash.x_offsets[i] * x_multi
      local y = top + i

      local tile = Field.tile_at(x, y)

      if not tile or tile:is_edge() then
        goto fail
      end

      tiles[#tiles + 1] = tile
    end

    viable_slashes[#viable_slashes + 1] = { slash.state, tiles }

    ::fail::
  end

  if #viable_slashes == 0 then
    return
  end

  local state, tiles = table.unpack(viable_slashes[math.random(#viable_slashes)])
  return state, tiles
end

local function facing_multiplier(entity)
  if entity:facing() == Direction.Left then
    return -1
  end
  return 1
end

---@param action Action
local function create_blade_attachment(action)
  local blade = action:create_attachment("BLADE")

  local blade_sprite = blade:sprite()
  blade_sprite:use_root_shader()
  blade_sprite:set_texture(TEXTURE)
  blade_sprite:set_palette(action:owner():palette())

  local blade_anim = blade:animation()
  blade_anim:load(ANIM_PATH)
  blade_anim:set_state("BLADE")

  return blade
end

---@param entity Entity
---@param props _BattleNetwork5.Colonel.Props
local function create_divide_factory(entity, props)
  local hit_props = HitProps.new(
    props.divide_damage,
    Hit.Flinch | Hit.Flash,
    Element.Sword,
    entity:context()
  )

  local function create_divide_action(remaining_divides)
    local enemy_ahead = nearest_enemy_ahead(entity)

    if not enemy_ahead then
      return
    end

    -- check remaining divides
    if not remaining_divides then
      remaining_divides = props.divides
    end

    if remaining_divides <= 0 then
      return
    end

    -- resolve slash
    local slash_state, slash_tiles = resolve_slash(
      facing_multiplier(entity),
      enemy_ahead:current_tile()
    )

    if not slash_state or not slash_tiles then
      return
    end

    -- create action
    local action = Action.new(entity, "CHARACTER_SWING_HILT")
    action:override_animation_frames({ { 1, props.divide_wind_up } })
    action:set_lockout(ActionLockout.new_sequence())

    local step = action:create_step()
    step.on_update_func = function()
      for _, tile in ipairs(slash_tiles) do
        tile:set_highlight(Highlight.Flash)
      end
    end

    action.on_execute_func = function()
      entity:set_counterable(true)

      local anim = entity:animation()
      anim:on_complete(function()
        entity:set_counterable(false)

        create_blade_attachment(action)

        anim:set_state("CHARACTER_SWING_HILT")

        local hit = false

        anim:on_complete(function()
          step:complete_step()

          if hit then
            return
          end

          local new_action = create_divide_action(remaining_divides - 1)

          if new_action then
            entity:queue_action(new_action)
          end
        end)

        -- attack tiles
        for _, tile in ipairs(slash_tiles) do
          local hitbox = Hitbox.new(entity:team())
          hitbox:set_hit_props(hit_props)
          hitbox.on_attack_func = function(_, c)
            if Character.from(c) then
              hit = true
            end
          end

          Field.spawn(hitbox, tile)
        end

        -- spawn slash artifact
        local slash_artifact = Artifact.new()
        slash_artifact:set_facing(entity:facing())
        slash_artifact:set_texture(SLASH_TEXTURE)

        local slash_anim = slash_artifact:animation()
        slash_anim:load(SLASH_ANIM_PATH)
        slash_anim:set_state(slash_state)
        slash_anim:on_complete(function()
          slash_artifact:delete()
        end)

        Field.spawn(slash_artifact, slash_tiles[2])

        Resources.play_audio(SLASH_SFX)
      end)
    end

    action.on_action_end_func = function()
      entity:set_counterable(false)
    end

    return action
  end

  return create_divide_action
end


-- copied from the falling rock lib
local function calculate_elevation_after(frame, acc, vel_y)
  return frame * ((frame + 1) / 2 * acc + vel_y)
end

local ROCK_ACC = 0.2

---@param team Team
---@param damage number
---@param spawn_tile Tile
local function spawn_cube(team, damage, spawn_tile)
  local spell = Spell.new()
  spell:set_texture(CUBE_TEXTURE)
  spell:set_shadow(CUBE_SHADOW)

  local anim = spell:animation()
  anim:load(CUBE_ANIM_PATH)
  anim:set_state("ROCK")

  spell:set_tile_highlight(Highlight.Solid)

  -- resolve initial elevation
  local vel_y = ROCK_ACC
  local elevation = calculate_elevation_after(36, ROCK_ACC, 0)
  spell:set_elevation(math.floor(elevation))

  spell.on_update_func = function()
    -- fall
    elevation = elevation - vel_y
    vel_y = vel_y + ROCK_ACC
    spell:set_elevation(math.floor(elevation))

    if elevation > 0 then
      return
    end

    spell:set_elevation(0)

    -- spawn the cube if we've landed
    local cube = CubesAndBouldersLib.new_rock_cube()
    cube:set_damage(damage)

    local obstacle = cube:create_obstacle()
    obstacle:set_owner(team)

    obstacle.on_spawn_func = function()
      spell:delete()

      if not obstacle:current_tile():is_walkable() then
        obstacle:delete()
      end
    end

    Field.spawn(obstacle, spell:current_tile())

    Resources.play_audio(CUBE_LAND_SFX)
    Field.shake(3, 30)
  end

  Field.spawn(spell, spawn_tile)
end

---@param entity Entity
---@param props _BattleNetwork5.Colonel.Props
local function create_cube_factory(entity, props)
  return function()
    local team = entity:team()
    local total_obstacles = #Field.find_obstacles(function(obstacle)
      local obstacle_team = obstacle:current_tile():team()
      return obstacle:owner() ~= nil and (obstacle_team == Team.Other or obstacle_team ~= team)
    end)

    if total_obstacles >= props.max_cubes then
      return
    end

    local total_pending = props.max_cubes - total_obstacles

    local action = Action.new(entity, "SUMMON_SOLDIERS")

    action.on_execute_func = function()
      entity:set_counterable(true)
    end

    action:on_anim_frame(2, function()
      entity:set_counterable(false)

      -- resolve tiles for spawning cubes
      local spawn_tiles = Field.find_tiles(function(tile)
        if tile:is_edge() then
          return false
        end

        if tile:team() ~= Team.Other and tile:team() == team then
          return false
        end

        local has_obstacle = false

        tile:find_obstacles(function(o)
          if o:owner() then
            has_obstacle = true
          end
          return false
        end)

        return not has_obstacle
      end)

      -- resolve nearest enemy to avoid spawning a cube on the same row as them
      local enemies = Field.find_nearest_characters(entity, function(c)
        return c:hittable() and not c:is_team(entity)
      end)

      local nearest_enemy = enemies[1]

      local blocked_rows = {}

      if nearest_enemy then
        blocked_rows[nearest_enemy:current_tile():y()] = true
      end

      -- spawn cubes
      while #spawn_tiles > 0 do
        if total_pending == 0 then
          break
        end

        -- take a random spawn tile
        local tile_i = math.random(#spawn_tiles)
        local spawn_tile = spawn_tiles[tile_i]
        spawn_tiles[tile_i] = spawn_tiles[#spawn_tiles]
        spawn_tiles[#spawn_tiles] = nil

        -- avoid spawning multiple cubes on the same row
        local y = spawn_tile:y()

        if not blocked_rows[y] then
          spawn_cube(team, props.cube_damage, spawn_tile)
          total_pending = total_pending - 1
          blocked_rows[y] = true
        end
      end
    end)

    action.on_action_end_func = function()
      entity:set_counterable(false)
    end

    return action
  end
end

---@param soldier Entity
---@param hit_props HitProps
local function spawn_soldier_slash(soldier, hit_props)
  Resources.play_audio(SWORD_SFX)

  local spawn_tile = soldier:get_tile(soldier:facing(), 1)

  if not spawn_tile then
    return
  end

  -- spawn spell
  local spell = Spell.new(soldier:team())
  spell:set_hit_props(hit_props)
  spell:attack_tiles({
    spawn_tile,
    spawn_tile:get_tile(soldier:facing(), 1),
  })
  Field.spawn(spell, spawn_tile)

  -- spawn visual
  local artifact = Artifact.new()
  artifact:set_facing(soldier:facing())
  artifact:set_texture(SOLDIER_SLASH_TEXTURE)

  local anim = artifact:animation()
  anim:load(SOLDIER_SLASH_ANIM_PATH)
  anim:set_state("LONG")
  anim:on_complete(function()
    spell:delete()
    artifact:delete()
  end)

  Field.spawn(artifact, spawn_tile)
end

---@param user Entity
local function find_hittable_tile_ahead(user)
  local facing = user:facing()
  local tile = user:get_tile(facing, 1)

  local found_hittable = false

  ---@param e Entity
  local hittable_test = function(e)
    if not e:is_team(user) and e:hittable() and not e:intangible() then
      found_hittable = true
    end
    return false
  end

  while tile do
    tile:find_characters(hittable_test)

    if found_hittable then
      return tile
    end

    tile:find_obstacles(hittable_test)

    if found_hittable then
      return tile
    end

    tile = tile:get_tile(facing, 1)
  end
end

---@param team Team
---@param direction Direction
---@param tile Tile
---@param hit_props HitProps
local function spawn_vulcan_attack(team, direction, tile, hit_props)
  local hit_tiles = { tile }

  if not tile:is_edge() then
    hit_tiles[2] = tile:get_tile(direction, 1)
  end

  for _, new_tile in ipairs(hit_tiles) do
    local spell = Spell.new(team)
    spell:set_hit_props(hit_props)
    spell.on_update_func = function(spell)
      spell:attack_tile()
      spell:delete()
    end
    spell.on_attack_func = function()
      local hit_artifact = bn_assets.HitParticle.new("PEASHOT")
      hit_artifact:set_offset(
        math.random(-24, 24),
        math.random(-32, -16)
      )
      Field.spawn(hit_artifact, spell:current_tile())
    end

    Field.spawn(spell, new_tile)
  end
end

---@param soldier Entity
---@param hit_props HitProps
local function spawn_soldier_bullet(soldier, hit_props)
  Resources.play_audio(RIFLE_SFX)

  local hit_tile = find_hittable_tile_ahead(soldier)

  if not hit_tile then
    return
  end

  -- impact effect
  local facing = soldier:facing()

  local impact_artifact = Artifact.new()
  impact_artifact:set_facing(facing)
  impact_artifact:set_texture(VULCAN_IMPACT_TEXTURE)
  impact_artifact:set_layer(-3)
  impact_artifact:set_elevation(math.random(16, 32))

  local impact_anim = impact_artifact:animation()
  impact_anim:load(VULCAN_IMPACT_ANIM_PATH)
  impact_anim:set_state("IMPACT")
  impact_anim:on_complete(function()
    impact_artifact:delete()
  end)

  Field.spawn(impact_artifact, hit_tile)

  -- Hit particle
  local hit_artifact = bn_assets.HitParticle.new("PEASHOT")
  hit_artifact:set_facing(facing)
  hit_artifact:set_offset(math.random(-10, 10), math.random(-15, -15))

  spawn_vulcan_attack(soldier:team(), facing, hit_tile, hit_props)
end

---@param obstacle Entity
---@param entity Entity
---@param props _BattleNetwork5.Colonel.Props
local function try_summoning_soldier(obstacle, entity, props)
  local obstacle_tile = obstacle:current_tile()
  local obstacle_x = obstacle_tile:x()
  local obstacle_y = obstacle_tile:y()

  -- resolve which soldier to spawn
  local prefix
  local face
  Field.find_characters(function(e)
    local e_tile = e:current_tile()

    if e:is_team(entity) or not e:hittable() or e_tile:y() ~= obstacle_y then
      return false
    end

    local x_multi = facing_multiplier(e)
    local enemy_x = e_tile:x() * x_multi
    local ref_x = obstacle_x * x_multi

    if enemy_x < ref_x then
      prefix = "RIFLE"
      face = e:facing_away()
    elseif enemy_x > ref_x and enemy_x <= ref_x + 2 then
      prefix = "SWORD"
      face = e:facing()
    end

    return false
  end)

  if not prefix then
    -- no soldier can be spawned
    return
  end

  obstacle:delete()

  -- resolve hit props
  local hit_props = HitProps.new(
    props.soldier_damage,
    Hit.Flinch,
    Element.None,
    entity:context()
  )

  if prefix == "SWORD" then
    hit_props.damage = hit_props.damage * 3
    hit_props.flags = hit_props.flags | Hit.Flash
    hit_props.element = Element.Sword
  end

  -- create soldier
  local soldier = Obstacle.new(entity:team())
  soldier:set_facing(face)
  soldier:set_texture(SOLDIER_TEXTURE)
  soldier:set_height(40)

  -- delay setting health to avoid getting deleted by lingering attacks from the obstacle
  local time = 0
  soldier.on_update_func = function()
    time = time + 1

    if time > 3 then
      soldier:set_health(1)
      soldier.on_update_func = nil
    end
  end

  local soldier_anim = soldier:animation()
  soldier_anim:load(SOLDIER_ANIM_PATH)
  soldier_anim:set_state(prefix .. "_IDLE")
  soldier_anim:on_frame(3, function()
    soldier_anim:set_state(prefix .. "_ATTACK")
    soldier_anim:set_playback(Playback.Loop)

    -- attack loops
    local complete_after = 1

    if prefix == "RIFLE" then
      complete_after = 3
    end

    soldier_anim:on_complete(function()
      complete_after = complete_after - 1

      if complete_after <= 0 then
        soldier:delete()
        return
      end
    end)

    -- attack
    soldier_anim:on_frame(2, function()
      if prefix == "SWORD" then
        spawn_soldier_slash(soldier, hit_props)
      else
        spawn_soldier_bullet(soldier, hit_props)
      end
    end)
  end)

  -- delete anim
  soldier.on_delete_func = function()
    soldier_anim:set_state(prefix .. "_IDLE")
    soldier_anim:set_playback(Playback.Loop)

    local delete_time = 0
    local timer_component = soldier:create_component(Lifetime.ActiveBattle)
    timer_component.on_update_func = function()
      delete_time = delete_time + 1

      if delete_time > 30 then
        soldier:erase()
      end
    end

    local scene_component = soldier:create_component(Lifetime.Scene)
    scene_component.on_update_func = function()
      local visible = delete_time // 2 % 2 == 0
      soldier:sprite():set_visible(visible)
    end
  end

  Field.spawn(soldier, obstacle:current_tile())
end

---@param team Team
---@param direction Direction
---@param palette string?
---@param callback fun(entity: Entity)
local function create_cape(team, direction, palette, callback)
  local cape = Spell.new(team)
  cape:set_facing(direction)
  cape:set_tile_highlight(Highlight.Solid)
  cape:set_texture(TEXTURE)
  cape:set_palette(palette)
  cape:set_elevation(20)
  cape:set_layer(-1)

  local cape_anim = cape:animation()
  cape_anim:load(ANIM_PATH)
  cape_anim:set_state("CAPE_FLY")
  cape_anim:set_playback(Playback.Loop)

  local hit_props = HitProps.new(0, Hit.Drain | Hit.Root | Hit.NoCounter, Element.None)
  hit_props.status_durations[Hit.Root] = 120
  cape:set_hit_props(hit_props)

  cape.on_update_func = function()
    cape:attack_tile()

    if cape:is_moving() then
      return
    end

    local next_tile = cape:get_tile(cape:facing(), 1)

    if not next_tile then
      cape:delete()
      return
    end

    cape:slide(next_tile, 9)
  end

  local landed = false
  cape.on_attack_func = function(_, e)
    if not Character.from(e) then
      cape:delete()
      return
    end

    cape_anim:set_state("CAPE_LAND")
    cape:set_facing(cape:facing_away())
    cape:set_tile_highlight(Highlight.None)
    cape.on_update_func = nil
    cape:set_elevation(0)

    cape:cancel_movement()
    cape:set_movement_offset(0, 0)
    e:current_tile():add_entity(cape)

    if not landed then
      landed = true
      callback(e)
    end
  end

  return cape
end

---@param character Entity
---@param hit_props HitProps
local function spawn_contact_spell(character, hit_props)
  local spell = Spell.new(character:team())
  spell:set_hit_props(hit_props)
  spell:set_auto_reserve(true)

  spell.on_update_func = function()
    if character:deleted() then
      spell:delete()
      return
    end

    character:current_tile():add_entity(spell)
    spell:attack_tile()
  end

  Field.spawn(spell, character:current_tile())
  return spell
end

---@param entity Entity
---@param props _BattleNetwork5.Colonel.Props
local function create_blind_rain_shower_factory(entity, props)
  return function()
    local contact_hit_props = HitProps.new(
      props.contact_damage,
      Hit.Flinch | Hit.Flash,
      Element.None,
      entity:context()
    )
    local contact_spell = spawn_contact_spell(entity, contact_hit_props)

    local action = Action.new(entity)
    action:set_lockout(ActionLockout.new_sequence())
    action:allow_auto_tile_reservation(false)

    local anim = entity:animation()

    local throw_step = action:create_step()
    local hidden_step = action:create_step()

    local cape
    local dest_tile, dest_facing
    local original_tile = entity:current_tile()
    local original_facing = entity:facing()

    throw_step.on_update_func = function()
      throw_step.on_update_func = nil

      anim:set_state("CAPELESS_SWING_HAND")

      anim:on_frame(2, function()
        cape = create_cape(entity:team(), entity:facing(), entity:palette(), function(e)
          -- we can stop hiding if the cape lands
          hidden_step:complete_step()

          -- resolve dest
          local tile_ahead = e:get_tile(e:facing(), 1)

          if tile_ahead and tile_ahead:is_shareable({ entity:id() }) and tile_ahead:is_walkable() then
            dest_tile = tile_ahead
            dest_facing = e:facing_away()
          end
        end)

        cape:on_erase(function()
          hidden_step:complete_step()
        end)

        local tile_ahead = entity:get_tile(entity:facing(), 1)

        if tile_ahead then
          Field.spawn(cape, tile_ahead)
        else
          cape:delete()
        end
      end)

      anim:on_complete(function()
        anim:set_state("CAPELESS_MOVE", { { 1, 1 }, { 2, 1 }, { 3, 1 }, { 5, 2 } })
        anim:on_complete(function()
          entity:hide()
          entity:enable_hitbox(false)

          throw_step:complete_step()
        end)
      end)
    end

    local reveal_step = action:create_step()
    reveal_step.on_update_func = function()
      reveal_step.on_update_func = nil

      if dest_tile and dest_facing then
        -- jump to the dest
        dest_tile:add_entity(entity)
        entity:set_facing(dest_facing)
      end

      entity:reveal()
      entity:enable_hitbox(true)
      entity:set_layer(-2)

      anim:set_state("CAPELESS_MOVE", { { 4, 1 }, { 3, 1 }, { 2, 1 }, { 1, 16 } })
      anim:on_complete(function()
        reveal_step:complete_step()

        if not dest_tile then
          -- cancel the action if the cape didn't land
          action:end_action()
        end
      end)
    end

    local attack_step = action:create_step()
    attack_step.on_update_func = function()
      attack_step.on_update_func = nil

      local hit_props = HitProps.new(
        props.rain_damage,
        Hit.Flinch,
        Element.Sword,
        entity:context()
      )

      local function spawn_attack()
        Resources.play_audio(SWORD_SFX)

        local tile = entity:get_tile(entity:facing(), 1)

        if not tile then
          return
        end

        local spell = Hitbox.new(entity:team())
        spell:set_hit_props(hit_props)
        Field.spawn(spell, tile)
      end

      anim:set_state("CAPELESS_STAB")
      anim:on_frame(2, spawn_attack)
      anim:on_frame(4, spawn_attack)
      anim:on_frame(6, spawn_attack)
      anim:on_complete(function()
        -- delete cape as our swing animation shows it on colonel's back
        cape:delete()

        anim:set_state("CHARACTER_SWING_HILT", { { 1, 8 } })
        anim:on_complete(function()
          spawn_attack()

          anim:set_state("CHARACTER_SWING_HILT")

          local attachment = create_blade_attachment(action)

          anim:on_complete(function()
            action:remove_attachment(attachment)
            attack_step:complete_step()
          end)
        end)
      end)
    end

    local return_step = action:create_step()
    return_step.on_update_func = function()
      return_step.on_update_func = nil

      contact_spell:delete()

      anim:set_state("CHARACTER_MOVE", { { 1, 1 }, { 2, 1 }, { 3, 1 }, { 4, 1 } })
      anim:on_complete(function()
        original_tile:add_entity(entity)
        entity:set_facing(original_facing)

        anim:set_state("CHARACTER_MOVE", { { 4, 1 }, { 3, 1 }, { 2, 1 }, { 1, 1 } })
        anim:on_complete(function()
          return_step:complete_step()
        end)
      end)
    end

    action.on_action_end_func = function()
      entity:enable_hitbox(true)
      entity:set_counterable(false)
      entity:reveal()
      entity:set_layer(0)

      original_tile:add_entity(entity)
      entity:set_facing(original_facing)

      if cape then
        cape:delete()
      end

      contact_spell:delete()
    end

    return action
  end
end

---@param character Entity
function character_init(character)
  local props = RANK_TO_PROPS[character:rank()] or RANK_TO_PROPS[Rank.V1]

  character:set_name("Colonel")
  character:set_height(62)
  character:set_health(props.health)
  character:set_texture(TEXTURE)
  character:set_palette(PALETTE)

  local anim = character:animation()
  anim:load(ANIM_PATH)
  anim:set_state("CHARACTER_IDLE")

  character.on_idle_func = function()
    anim:set_state("CHARACTER_IDLE")
  end

  -- spawning enemies

  character.on_update_func = function()
    Field.find_obstacles(function(o)
      if o:owner() then
        try_summoning_soldier(o, character, props)
      end

      return false
    end)
  end

  -- AI

  local ai = Ai.new_ai(character)

  local random_movement_factory = create_random_movement_factory(character, props.idle_time)
  local same_row_movement_factory = create_same_row_movement_factory(character, props.idle_time)
  local front_row_movement_factory = create_front_row_movement_factory(character, 0)
  local divide_factory = create_divide_factory(character, props)
  local cannon_factory = create_cannon_factory(character, props.cannon_damage)
  local cube_factory = create_cube_factory(character, props)

  local blind_rain_shower_factory = create_blind_rain_shower_factory(character, props)

  local divide_plan = ai:create_plan()
  divide_plan:set_weight(2)
  divide_plan:set_action_iter_factory(function()
    return IteratorLib.chain(
      IteratorLib.take(4, random_movement_factory),
      IteratorLib.take(1, divide_factory)
    )
  end)

  local cube_plan = ai:create_plan()
  cube_plan:set_repeat_cooldown(2)
  cube_plan:set_action_iter_factory(function()
    return IteratorLib.take(1, cube_factory)
  end)

  local cannon_plan = ai:create_plan()
  cannon_plan:set_repeat_cooldown(2)
  cannon_plan:set_action_iter_factory(function()
    return IteratorLib.chain(
      IteratorLib.take(1, function()
        if not discombobulated(character) and not has_enemies_directly_ahead(character) then
          return same_row_movement_factory()
        end
      end),
      IteratorLib.take(1, cannon_factory)
    )
  end)

  if props.rain_damage then
    local blind_plan = ai:create_plan()
    blind_plan:set_repeat_cooldown(2)
    blind_plan:set_action_iter_factory(function()
      return IteratorLib.short_circuiting_chain(
        IteratorLib.take(1, function()
          local at_critical_health = character:health() <= character:max_health() // 2

          if at_critical_health and not discombobulated(character) then
            return front_row_movement_factory()
          end
        end),
        IteratorLib.take(1, blind_rain_shower_factory)
      )
    end)
  end
end
