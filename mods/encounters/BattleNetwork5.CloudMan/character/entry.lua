---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.ai
local Ai = require("dev.konstinople.library.ai")

local TEXTURE = Resources.load_texture("battle.png")
local ANIM_PATH = "battle.animation"

local THUNDER_TEXTURE = bn_assets.load_texture("thunder_bn6.png")
local THUNDER_ANIM_PATH = bn_assets.fetch_animation_path("thunder_bn6.animation")

local STORM_TEXTURE = Resources.load_texture("electric_storm.png")
local STORM_SHADOW_TEXTURE = Resources.load_texture("electric_storm_shadow.png")
local STORM_ANIM_PATH = "electric_storm.animation"

local MANY_CLOUD_ATTACK_SFX = Resources.load_audio("many_cloud_thunder.ogg")
local CROSS_SPARK_SFX = bn_assets.load_audio("thunder.ogg")
local SUMMON_STORM_SFX = Resources.load_audio("summon_storm.ogg")

---@generic T
---@param t table<Rank, T>
---@return table<Rank, T>
local function apply_bn5_ranks(t)
  t[Rank.Alpha] = t[Rank.V2]
  t[Rank.Beta]  = t[Rank.V3]
  t[Rank.Omega] = t[Rank.SP]
  return t
end

local RANK_TO_HP = apply_bn5_ranks({
  [Rank.V1] = 700,
  [Rank.V2] = 900,
  [Rank.V3] = 1300,
  [Rank.SP] = 1500,
})

local RANK_TO_CLOUD_COVERAGE = apply_bn5_ranks({
  [Rank.V1] = 2 / 3,
  [Rank.V2] = 5 / 6,
  [Rank.V3] = 5 / 6,
  [Rank.SP] = 5 / 6,
})

local RANK_TO_CHARGE_LOOP = apply_bn5_ranks({
  [Rank.V1] = 8,
  [Rank.V2] = 7,
  [Rank.V3] = 6,
  [Rank.SP] = 5,
})

local RANK_TO_LIGHT_DAMAGE = apply_bn5_ranks({
  [Rank.V1] = 40,
  [Rank.V2] = 60,
  [Rank.V3] = 120,
  [Rank.SP] = 140
})

local RANK_TO_HEAVY_DAMAGE = apply_bn5_ranks({
  [Rank.V1] = 60,
  [Rank.V2] = 80,
  [Rank.V3] = 160,
  [Rank.SP] = 200,
})

---@param character Entity
local function discombobulated(character)
  return character:remaining_status_time(Hit.Blind) > 0 or
      character:remaining_status_time(Hit.Confuse) > 0
end

---@param entity Entity
local function create_many_cloud_movement_factory(entity)
  -- remember movement direction outside of the generator
  -- so we can continue our movement direction in new actions
  local move_direction = Direction.Up

  return function()
    local action = Action.new(entity)
    action:set_lockout(ActionLockout.new_sequence())

    local step = action:create_step()
    local movements = 0
    local idle = 0
    step.on_update_func = function()
      if entity:is_moving() then
        return
      end

      local any_paralyzed = false
      Field.find_characters(function(c)
        if c:hittable() and c:remaining_status_time(Hit.Paralyze) > 0 then
          any_paralyzed = true
        end

        return false
      end)

      if any_paralyzed then
        step:complete_step()
        return
      end

      if idle > 0 then
        idle = idle - 1
        return
      end

      if movements >= 3 then
        step:complete_step()
        return
      end

      movements = movements + 1

      local tile = entity:get_tile(move_direction, 1)

      if not tile or not entity:can_move_to(tile) then
        move_direction = Direction.reverse(move_direction)
        entity:get_tile(move_direction, 1)
      end

      if tile then
        entity:slide(tile, 56)
      end

      idle = 4
    end

    return action
  end
end

---@param animation Animation
---@param ... string | [string, number] | function
local function animation_chain(animation, ...)
  local list = table.pack(...)
  local i = 1

  local function execute_next()
    local arg = list[i]
    i = i + 1

    if not arg then
      return
    end

    local t = type(arg)
    if t == "string" then
      animation:set_state(arg)
      animation:on_complete(function()
        execute_next()
      end)
    elseif t == "function" then
      arg()
      execute_next()
    else
      local remaining = arg[2]

      animation:set_state(arg[1])
      animation:set_playback(Playback.Loop)
      animation:on_complete(function()
        remaining = remaining - 1

        if remaining <= 0 then
          execute_next()
        end
      end)
    end
  end

  execute_next()
end

---@param character Entity
local function create_cross_spark_factory(character)
  return function()
    local action = Action.new(character, "COUNTERABLE")
    action:set_lockout(ActionLockout.new_sequence())

    local rank = character:rank()
    local max_charge_loops = RANK_TO_CHARGE_LOOP[rank] or RANK_TO_CHARGE_LOOP[Rank.V1]
    local damage = RANK_TO_HEAVY_DAMAGE[rank] or RANK_TO_HEAVY_DAMAGE[Rank.V1]

    local step = action:create_step()
    local spawned = 0
    local cloud = nil
    step.on_update_func = function()
      if cloud and not cloud:deleted() then
        return
      end

      if spawned >= 4 then
        step:complete_step()
        return
      end

      local tiles = {}

      ---@param tile Tile?
      local function try_add_tile(tile)
        if
            tile and
            not tile:is_edge() and
            not tile:is_reserved() and
            (tile:team() ~= character:team() or tile:team() == Team.Other)
        then
          tiles[#tiles + 1] = tile
        end
      end

      Field.find_characters(function(character)
        try_add_tile(character:get_tile(Direction.Left, 1))
        try_add_tile(character:get_tile(Direction.Right, 1))
        try_add_tile(character:get_tile(Direction.Up, 1))
        try_add_tile(character:get_tile(Direction.Down, 1))
        return false
      end)

      if #tiles == 0 then
        step:complete_step()
        return
      end

      local tile = tiles[math.random(#tiles)]

      cloud = Obstacle.new(character:team())
      cloud:set_texture(TEXTURE)

      cloud:add_aux_prop(AuxProp.new():declare_immunity(~0))

      cloud:set_hit_props(HitProps.new(
        damage,
        Hit.Flinch | Hit.Flash,
        Element.Elec,
        character:context()
      ))

      local can_attack = false

      local animation = cloud:animation()
      animation:load(ANIM_PATH)
      animation_chain(
        animation,
        { "CROSS_SPARK_CHARGE", max_charge_loops },
        "CROSS_SPARK_EXTEND",
        function()
          can_attack = true
          Resources.play_audio(CROSS_SPARK_SFX)
        end,
        { "CROSS_SPARK_LOOP", 3 },
        function()
          can_attack = false
        end,
        "CROSS_SPARK_RETRACT",
        function()
          cloud:delete()
        end
      )

      cloud.on_update_func = function()
        if not can_attack then
          return
        end

        cloud:attack_tile()
        cloud:attack_tile(cloud:get_tile(Direction.Up, 1))
        cloud:attack_tile(cloud:get_tile(Direction.Down, 1))
        cloud:attack_tile(cloud:get_tile(Direction.Left, 1))
        cloud:attack_tile(cloud:get_tile(Direction.Right, 1))
      end

      cloud.on_collision_func = function(_, other)
        local particle = bn_assets.HitParticle.new("ELEC")

        particle:set_offset(
          math.random(-24, 24),
          math.random(-24, 0)
        )

        Field.spawn(particle, other:current_tile())
      end

      Field.spawn(cloud, tile)

      spawned = spawned + 1
    end

    action.on_execute_func = function()
      character:set_counterable()

      local animation = character:animation()
      animation:on_complete(function()
        character:set_counterable(false)

        animation:set_state("ATTACK_LOOP")
        animation:set_playback(Playback.Loop)
      end)
    end

    return action
  end
end

local function spawn_cloud(character, spawn_tile)
  local cloud = Obstacle.new(character:team())
  cloud:set_facing(character:facing())
  cloud:set_texture(TEXTURE)
  cloud:set_height(25)
  cloud:set_health(1)

  local cloud_anim = cloud:animation()
  cloud_anim:load(ANIM_PATH)
  cloud_anim:set_state("CLOUD")
  cloud_anim:set_playback(Playback.Loop)

  cloud.on_delete_func = function()
    cloud_anim:set_state("CLOUD_POOF")
    cloud_anim:on_complete(function()
      cloud:erase()
    end)
  end

  cloud:add_aux_prop(AuxProp.new():declare_immunity(~0))

  Field.spawn(cloud, spawn_tile)

  return cloud
end

-- adapted from thunder to avoid cheesing from walking back + forth
local function get_chase_direction(entity, aggressor_id, last_movement_horizontal)
  local direction_table = { Direction.Up, Direction.Down, Direction.Left, Direction.Right }

  local enemy_list = Field.find_nearest_characters(entity, function(character)
    if not character or character:id() == aggressor_id then return false end
    if character:deleted() or character:will_erase_eof() then return false end
    if not character:spawned() then return false end
    return not character:is_team(entity:team()) and character:hittable()
  end)

  local own_tile = entity:current_tile()

  if #enemy_list == 0 then
    return direction_table[math.random(1, #direction_table)], false
  end

  local target = enemy_list[1]
  local target_tile = target:current_tile()
  local own_coordinates = { x = own_tile:x(), y = own_tile:y() }
  local target_coordinates = { x = target_tile:x(), y = target_tile:y() }

  local horizontal_dir = Direction.None
  local vertical_dir = Direction.None

  if own_coordinates.x < target_coordinates.x then
    horizontal_dir = Direction.Right
  elseif own_coordinates.x > target_coordinates.x then
    horizontal_dir = Direction.Left
  end

  if own_coordinates.y < target_coordinates.y then
    vertical_dir = Direction.Down
  elseif own_coordinates.y > target_coordinates.y then
    vertical_dir = Direction.Up
  end

  if horizontal_dir ~= Direction.None and not last_movement_horizontal then
    return horizontal_dir, true
  end

  if vertical_dir ~= Direction.None then
    return vertical_dir, false
  end

  -- try to move horizontally again
  if horizontal_dir ~= Direction.None then
    return horizontal_dir, true
  end

  return direction_table[math.random(1, #direction_table)], false
end

---@param character Entity
local function spawn_electric_storm(character)
  local tiles = Field.find_tiles(function(tile)
    return not character:is_team(tile:team()) and not tile:is_edge() and not tile:is_reserved()
  end)

  if #tiles == 0 then
    return
  end

  local spawn_tile = tiles[math.random(#tiles)]

  local spell = Spell.new(character:team())
  spell:set_texture(STORM_TEXTURE)
  spell:set_shadow(STORM_SHADOW_TEXTURE)

  local anim = spell:animation()
  anim:load(STORM_ANIM_PATH)
  anim:set_state("DEFAULT")
  anim:set_playback(Playback.Loop)

  local rank = character:rank()
  local damage = RANK_TO_HEAVY_DAMAGE[rank] or RANK_TO_HEAVY_DAMAGE[Rank.V1]
  spell:set_hit_props(HitProps.new(
    damage,
    Hit.PierceGuard | Hit.Flinch | Hit.Flash,
    Element.Elec,
    character:context()
  ))

  local owner_id = character:id()
  local last_moved_horizontally = false
  local delay = 16
  spell.on_update_func = function()
    spell:attack_tile()

    if delay > 0 then
      delay = delay - 1
      return
    end

    if spell:is_moving() then
      return
    end

    local direction
    direction, last_moved_horizontally = get_chase_direction(spell, owner_id, last_moved_horizontally)

    local tile = spell:get_tile(direction, 1)

    if not tile or tile:is_edge() then
      direction = Direction.reverse(direction)
      tile = spell:get_tile(direction, 1)
    end

    if tile then
      spell:slide(tile, 56)
    end
  end

  Resources.play_audio(SUMMON_STORM_SFX)

  Field.spawn(spell, spawn_tile)

  return spell
end

---@param character Entity
local function create_electric_storm_factory(character)
  return function()
    local action = Action.new(character)
    action:set_lockout(ActionLockout.new_sequence())

    local hide_step = action:create_step()

    ---@type Entity[]
    local spawned_clouds = {}
    local function spawn_wiggle_cloud(spawn_tile)
      local cloud = spawn_cloud(character, spawn_tile)

      if math.abs(spawn_tile:x() - character:current_tile():x()) <= 2 then
        cloud:set_facing(character:facing())
      end

      cloud:on_delete(function()
        for i, c in ipairs(spawned_clouds) do
          if c:id() == cloud:id() then
            -- swap remove
            spawned_clouds[i] = spawned_clouds[#spawned_clouds]
            spawned_clouds[#spawned_clouds] = nil
            break
          end
        end
      end)

      spawned_clouds[#spawned_clouds + 1] = cloud
    end

    local spawn_clouds_step = action:create_step()
    spawn_clouds_step.on_update_func = function()
      local character_x = character:current_tile():x()
      local reserved_exclude_list = { character:id() }
      local tiles = Field.find_tiles(function(tile)
        return
            not tile:is_edge() and
            not tile:is_reserved(reserved_exclude_list) and
            (
              character:is_team(tile:team()) or
              tile:team() == Team.Other or
              math.abs(tile:x() - character_x) <= 2
            )
      end)

      spawn_clouds_step:complete_step()

      local spawn_limit = math.min(math.max(#tiles - 2, 5), #tiles)

      for i = 1, spawn_limit do
        local tile = table.remove(tiles, math.random(#tiles))
        spawn_wiggle_cloud(tile)
      end

      if #spawned_clouds == 0 then
        spawn_wiggle_cloud(character:current_tile())
      end
    end

    local fake_juggle_step = action:create_step()
    local time_limit = 60 * 5
    local wiggling_cloud
    fake_juggle_step.on_update_func = function()
      if time_limit <= 0 then
        fake_juggle_step:complete_step()
        return
      end

      time_limit = time_limit - 1

      if wiggling_cloud and not wiggling_cloud:deleted() then
        return
      end

      if #spawned_clouds == 0 then
        fake_juggle_step:complete_step()
        return
      end

      wiggling_cloud = spawned_clouds[math.random(#spawned_clouds)]
      local cloud_anim = wiggling_cloud:animation()
      cloud_anim:set_state("CLOUD_WIGGLE")

      cloud_anim:on_complete(function()
        cloud_anim:set_state("CLOUD")
        cloud_anim:set_playback(Playback.Loop)
        wiggling_cloud = nil
      end)

      local tile = wiggling_cloud:current_tile()
      tile:add_entity(character)
      tile:remove_entity(character)
      character:set_facing(wiggling_cloud:facing())
    end

    action.on_execute_func = function()
      local current_tile = character:current_tile()

      local hiding_spell = Spell.new()
      hiding_spell:set_texture(TEXTURE)
      hiding_spell:set_facing(character:facing())

      local hiding_anim = hiding_spell:animation()
      hiding_anim:load(ANIM_PATH)
      hiding_anim:set_state("HIDE")
      hiding_anim:on_complete(function()
        hide_step:complete_step()
        hiding_spell:delete()

        local storm = spawn_electric_storm(character)

        action:on_end(function()
          if storm and not storm:deleted() then
            storm:delete()
          end
        end)
      end)

      action:on_end(function()
        if not hiding_spell:deleted() then
          hiding_spell:delete()
        end
      end)

      Field.spawn(hiding_spell, current_tile)

      hiding_spell.on_spawn_func = function()
        current_tile:remove_entity(character)
      end
    end

    action.on_action_end_func = function()
      for i = #spawned_clouds, 1, -1 do
        spawned_clouds[i]:delete()
      end

      character:current_tile():add_entity(character)
    end

    return action
  end
end

---@param duration number
local function create_idle_factory(character, duration)
  return function()
    local action = Action.new(character)
    action:set_lockout(ActionLockout.new_sequence())

    local time = 0
    local step = action:create_step()
    step.on_update_func = function()
      if time < duration then
        time = time + 1
        return
      end

      step:complete_step()
    end

    return action
  end
end

---@param character Entity
local function create_warp_back_factory(character)
  local function resolve_target_tile()
    local tiles = Field.find_tiles(function(tile)
      if tile:is_edge() or (tile:team() ~= character:team() and tile:team() ~= Team.Other) then
        return false
      end

      local tile_behind = tile:get_tile(Direction.reverse(tile:facing()), 1)

      return tile_behind ~= nil and tile_behind:is_edge()
    end)


    if #tiles > 0 then
      return tiles[math.random(#tiles)]
    end

    return character:current_tile()
  end

  return function()
    local action = Action.new(character)
    action:set_lockout(ActionLockout.new_sequence())

    local step = action:create_step()
    local target_tile

    action.on_execute_func = function()
      target_tile = resolve_target_tile()

      if target_tile == character:current_tile() then
        step:complete_step()
        return
      end

      target_tile:reserve_for(character)

      local hiding_spell = Spell.new()
      hiding_spell:set_texture(TEXTURE)
      hiding_spell:set_facing(character:facing())

      local hiding_anim = hiding_spell:animation()
      hiding_anim:load(ANIM_PATH)
      hiding_anim:set_state("HIDE")
      hiding_anim:on_complete(function()
        step:complete_step()
        hiding_spell:delete()
      end)

      action:on_end(function()
        if not hiding_spell:deleted() then
          hiding_spell:delete()
        end
      end)

      Field.spawn(hiding_spell, character:current_tile())

      hiding_spell.on_spawn_func = function()
        character:current_tile():remove_entity(character)
      end
    end

    action.on_action_end_func = function()
      if target_tile then
        target_tile:remove_reservation_for(character)
      else
        target_tile = resolve_target_tile()
      end

      target_tile:add_entity(character)
      character:set_facing(target_tile:facing())
    end

    return action
  end
end

---@param character Entity
---@param cloud Entity
local function spawn_many_cloud_thunder(character, cloud)
  Resources.play_audio(MANY_CLOUD_ATTACK_SFX)

  local spell = Spell.new(character:team())
  spell:set_facing(cloud:facing())
  spell:set_elevation(16)
  spell:set_texture(THUNDER_TEXTURE)

  local animation = spell:animation()
  animation:load(THUNDER_ANIM_PATH)
  animation:set_state("THUNDER_START")
  animation:set_playback(Playback.Loop)

  local rank = character:rank()
  local damage = RANK_TO_LIGHT_DAMAGE[rank] or RANK_TO_LIGHT_DAMAGE[Rank.V1]
  spell:set_hit_props(HitProps.new(
    damage,
    Hit.Paralyze,
    Element.Elec,
    character:context()
  ))

  spell.on_update_func = function()
    spell:attack_tile()

    local next_tile = spell:get_tile(spell:facing(), 1)

    if not next_tile then
      spell:delete()
      return
    end

    spell:slide(next_tile, 13)
  end

  spell.on_collision_func = function()
    spell:delete()

    local particle = bn_assets.HitParticle.new("ELEC")

    particle:set_offset(
      math.random(-24, 24),
      math.random(-24, 0)
    )

    Field.spawn(particle, spell:current_tile())
  end

  Field.spawn(spell, cloud:current_tile())
end

---@param character Entity
function character_init(character)
  if character:rank() == Rank.V1 then
    character:set_name("CloudMan")
  else
    character:set_name("CloudMn")
  end

  character:set_height(62)
  character:set_element(Element.Elec)
  character:ignore_hole_tiles()
  character:ignore_negative_tile_effects()
  character:set_texture(TEXTURE)

  local anim = character:animation()
  anim:load(ANIM_PATH)
  anim:set_state("CHARACTER_IDLE")
  anim:set_playback(Playback.Loop)

  character.on_idle_func = function()
    anim:set_state("CHARACTER_IDLE")
    anim:set_playback(Playback.Loop)
  end

  local rank = character:rank()
  character:set_health(RANK_TO_HP[rank])

  -- clouds
  ---@type Entity[]
  local clouds = {}

  local function find_protective_cloud_spawn_tiles()
    local current_column = character:current_tile():x()
    return Field.find_tiles(function(tile)
      if tile:x() == current_column or tile:is_reserved() or tile:is_edge() then
        -- can't be in cloudman's column
        -- some regular checks as well
        return false
      end

      if math.abs(tile:x() - current_column) <= 2 then
        -- within two columns
        return true
      end

      if tile:team() ~= character:team() then
        return false
      end

      local tile_behind = tile:get_tile(Direction.reverse(tile:facing()), 1)

      if tile_behind and tile_behind:is_edge() then
        -- same team back row
        return true
      end

      return tile:facing() == character:facing()
    end)
  end

  local cloud_coverage = RANK_TO_CLOUD_COVERAGE[rank] or RANK_TO_CLOUD_COVERAGE[Rank.V1]
  ---@param tiles Tile[]
  local function calculate_cloud_cap(tiles)
    local max_spawns = #clouds + #tiles
    return math.min(math.max(math.floor(max_spawns * cloud_coverage), 3), max_spawns)
  end

  local function spawn_protective_cloud(spawn_tile)
    local cloud = spawn_cloud(character, spawn_tile)

    cloud:on_delete(function()
      for i, c in ipairs(clouds) do
        if c:id() == cloud:id() then
          -- swap remove
          clouds[i] = clouds[#clouds]
          clouds[#clouds] = nil
          break
        end
      end
    end)

    clouds[#clouds + 1] = cloud
  end

  local function clear_clouds()
    for i = #clouds, 1, -1 do
      clouds[i]:delete()
    end
  end

  local spawning_clouds = false
  local attacking_with_clouds = false
  local time = 0
  local cloud_attack_cooldown = 8
  character.on_update_func = function()
    time = time + 1

    -- handle cloud spawning
    if spawning_clouds and time % 20 == 0 and time // 60 % 2 == 0 then
      local tiles = find_protective_cloud_spawn_tiles()
      local cap = calculate_cloud_cap(tiles)

      if cap > #clouds then
        local tile = tiles[math.random(#tiles)]
        spawn_protective_cloud(tile)
      end
    end

    -- handle cloud attacks
    if cloud_attack_cooldown > 0 then
      cloud_attack_cooldown = cloud_attack_cooldown - 1
    end

    if attacking_with_clouds and cloud_attack_cooldown <= 0 then
      ---@type Entity[]
      local attackers = {}

      for _, cloud in ipairs(clouds) do
        local dist = 1

        if cloud:facing() == Direction.None then
          goto continue
        end

        while true do
          local tile = cloud:get_tile(cloud:facing(), dist)

          if not tile or tile:is_edge() then
            break
          end

          dist = dist + 1

          -- find an enemy to hit
          local contains_enemy = false

          tile:find_characters(function(o)
            if
                o:hittable() and
                not character:is_team(o:team()) and
                o:id() ~= character:id() and
                o:remaining_status_time(Hit.Paralyze) == 0
            then
              contains_enemy = true
            end

            return false
          end)

          if contains_enemy then
            attackers[#attackers + 1] = cloud
            break
          end

          -- make sure nothing is blocking our attack
          local contains_obstacle = false

          tile:find_obstacles(function(o)
            if o:hittable() then
              contains_obstacle = true
            end

            return false
          end)

          if contains_obstacle then
            break
          end
        end

        ::continue::
      end

      if #attackers > 0 then
        local cloud = attackers[math.random(#attackers)]

        local cloud_anim = cloud:animation()
        animation_chain(
          cloud_anim,
          { "CLOUD_SPARK", 2 },
          function()
            cloud_anim:set_state("CLOUD")
            cloud_anim:set_playback(Playback.Loop)

            spawn_many_cloud_thunder(character, cloud)
          end
        )

        cloud_attack_cooldown = 52
      end
    end
  end

  -- AI

  local ai = Ai.new_ai(character)

  local many_cloud_movement_factory = create_many_cloud_movement_factory(character)
  local cross_spark_factory = create_cross_spark_factory(character)
  local electric_storm_factory = create_electric_storm_factory(character)
  local idle_factory = create_idle_factory(character, 32)
  local short_idle_factory = create_idle_factory(character, 8)
  local warp_back_factory = create_warp_back_factory(character)

  local just_spawned = true

  local plan = ai:create_plan()
  plan:set_action_iter_factory(function()
    return Ai.IteratorLib.chain(
      function()
        if spawning_clouds then
          return
        end

        spawning_clouds = true
        attacking_with_clouds = true

        local tiles = find_protective_cloud_spawn_tiles()

        for i = 1, calculate_cloud_cap(tiles) do
          local tile = table.remove(tiles, math.random(#tiles))
          spawn_protective_cloud(tile)
        end
      end,
      Ai.IteratorLib.take(1, many_cloud_movement_factory),
      function()
        attacking_with_clouds = false
      end,
      Ai.IteratorLib.take(1, cross_spark_factory),
      function()
        -- clear clouds to increase movement options
        clear_clouds()
        spawning_clouds = false
      end,
      Ai.IteratorLib.short_circuiting_chain(
        Ai.IteratorLib.take(1, function()
          if not just_spawned and math.random(2) == 1 then
            -- use electric storm just after cross spark
            -- only a 50% chance if it's already been seen
            return
          end

          just_spawned = false

          return electric_storm_factory()
        end),
        Ai.IteratorLib.take(1, idle_factory)
      ),
      Ai.IteratorLib.take(1, short_idle_factory),
      Ai.IteratorLib.take(1, warp_back_factory)
    )
  end)
end
