---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.ai
local Ai = require("dev.konstinople.library.ai")

local TEXTURE = Resources.load_texture("battle.png")
local ANIM_PATH = "battle.animation"

local BAT_TEXTURE = Resources.load_texture("bat.png")
local BAT_ANIM_PATH = "bat.animation"

local BAT_EXPLOSION_TEXTURE = bn_assets.load_texture("small_explosion.png")
local BAT_EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("small_explosion.animation")

local CRUSH_NOISE_SFX = bn_assets.load_audio("elecpulse.ogg")
local SHADEMAN_WINGS_SFX = Resources.load_audio("shademan_wings.ogg")
local CLAW_SFX = bn_assets.load_audio("thawk_swing.ogg")
local FLAP_SFX = bn_assets.load_audio("flap.ogg")
local DRAIN_SFX = bn_assets.load_audio("rush_bite.ogg")

local DRAIN_COLOR = Color.new(180, 16, 48)
local BLACK = Color.new(0, 0, 0)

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
  [Rank.V1] = 600,
  [Rank.V2] = 1000,
  [Rank.V3] = 1200,
  [Rank.SP] = 1500,
})

local RANK_TO_CONTACT_DAMAGE = apply_bn5_ranks({
  [Rank.V1] = 30,
  [Rank.V2] = 60,
  [Rank.V3] = 100,
  [Rank.SP] = 200,
})

local RANK_TO_BAT_DAMAGE = apply_bn5_ranks({
  [Rank.V1] = 40,
  [Rank.V2] = 80,
  [Rank.V3] = 120,
  [Rank.SP] = 200
})

local RANK_TO_BAT_HP = apply_bn5_ranks({
  [Rank.V1] = function() return math.random(2, 4) end,
  [Rank.V2] = function() return math.random(6, 8) end,
  [Rank.V3] = function() return math.random(9, 12) end,
  [Rank.SP] = function() return math.random(16, 19) end
})

local RANK_TO_BAT_COUNT = apply_bn5_ranks({
  [Rank.V1] = 1,
  [Rank.V2] = 2,
  [Rank.V3] = 3,
  [Rank.SP] = 3
})

---Randomly adds +1 it seems
local RANK_TO_BAT_MOVE_DURATION = apply_bn5_ranks({
  [Rank.V1] = 32,
  [Rank.V2] = 28,
  [Rank.V3] = 24,
  [Rank.SP] = 20
})

local RANK_TO_CLAW_DAMAGE = apply_bn5_ranks({
  [Rank.V1] = 80,
  [Rank.V2] = 100,
  [Rank.V3] = 200,
  [Rank.SP] = 300,
})

local RANK_TO_DRAIN_DAMAGE = apply_bn5_ranks({
  [Rank.V1] = 10,
  [Rank.V2] = 20,
  [Rank.V3] = 30,
  [Rank.SP] = 40,
})

local RANK_TO_MOVEMENT_DELAY = apply_bn5_ranks({
  [Rank.V1] = function() return 30 end,
  [Rank.V2] = function() return 30 - math.random(0, 2) * 4 end,
  [Rank.V3] = function() return 30 - math.random(0, 3) * 4 end,
  [Rank.SP] = function() return 30 - math.random(1, 5) * 4 end
})

---@param character Entity
local function discombobulated(character)
  return character:remaining_status_time(Hit.Blind) > 0 or
      character:remaining_status_time(Hit.Confuse) > 0
end

---@param character Entity
---@param hit_props HitProps
local function spawn_contact_spell(character, hit_props)
  local spell = Spell.new(character:team())
  spell:set_hit_props(hit_props)

  spell.on_update_func = function()
    if character:deleted() then
      spell:delete()
      return
    end

    character:current_tile():add_entity(spell)
    spell:attack_tile()
  end

  Field.spawn(spell, 0, 0)
  return spell
end

---@param entity Entity
---@param end_idle_duration number
---@param select_tile fun(): Tile?
local function create_move_factory(entity, end_idle_duration, select_tile)
  return function()
    local action = Action.new(entity)
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
      local tile = select_tile()

      if tile then
        entity:queue_default_player_movement(tile)
      end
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

---@param character Entity
local function create_random_move_factory(character)
  return function()
    local move_delay = RANK_TO_MOVEMENT_DELAY[character:rank()]()

    return create_move_factory(character, move_delay, function()
      return Ai.pick_same_team_tile(character)
    end)()
  end
end

---@param character Entity
local function create_claw_factory(character)
  -- utils
  local filter_tile = function(tile)
    if character:can_move_to(tile) then
      return tile
    end
  end

  ---@return Tile?
  local function resolve_dest_tile_from_character(other)
    local tiles = {}
    tiles[#tiles + 1] = filter_tile(other:get_tile(other:facing(), 1))
    tiles[#tiles + 1] = filter_tile(other:get_tile(other:facing_away(), 1))

    if #tiles > 0 then
      return tiles[math.random(#tiles)]
    end
  end

  ---@param other Entity
  local function character_search_fn(other)
    if other:is_team(character:team()) or not other:hittable() then
      return false
    end

    return resolve_dest_tile_from_character(other) ~= nil
  end

  ---@param tile Tile?
  local function spawn_attack_spell(tile)
    if not tile then return end

    local spell = Spell.new(character:team())
    spell:set_hit_props(
      HitProps.new(
        RANK_TO_CLAW_DAMAGE[character:rank()],
        Hit.Flinch | Hit.Flash,
        Element.Sword,
        character:context()
      )
    )

    spell.on_update_func = function()
      spell:attack_tile()
      spell:attack_tile(spell:get_tile(Direction.Up, 1))
      spell:attack_tile(spell:get_tile(Direction.Down, 1))
      spell:delete()
    end

    Field.spawn(spell, tile)
  end

  local animation = character:animation()

  -- the factory
  return function()
    if discombobulated(character) then
      return
    end

    local nearby_opponents = Field.find_characters(character_search_fn)

    if #nearby_opponents == 0 then
      return
    end

    local target_tile = resolve_dest_tile_from_character(
      nearby_opponents[math.random(#nearby_opponents)]
    ) --[[@as Tile]]

    local action = Action.new(character)
    action:set_lockout(ActionLockout.new_sequence())

    local move_step = action:create_step()
    local attack_step = action:create_step()
    move_step.on_update_func = function()
      character:set_facing(character:current_tile():facing())

      if character:is_moving() then
        return
      end

      move_step:complete_step()

      -- start attack
      character:set_counterable(true)
      animation:set_state("BLACK_CLAW_START")
      animation:on_complete(function()
        character:set_counterable(false)

        Resources.play_audio(CLAW_SFX)

        animation:set_state("BLACK_CLAW_END")
        animation:on_frame(3, function()
          local tile = character:get_tile(character:facing(), 1)
          spawn_attack_spell(tile)
        end)

        animation:on_complete(function()
          attack_step:complete_step()
        end)
      end)
    end

    action.on_execute_func = function()
      character:queue_default_player_movement(target_tile)
    end

    action.on_action_end_func = function()
      character:set_counterable(false)
    end

    return action
  end
end

---@param character Entity
local function create_bat_factory(character)
  local animation = character:animation()
  local function filter_bat_tile(tile)
    if tile and not tile:is_edge() and not tile:is_reserved() then
      return tile
    end
  end

  local function resolve_bat_tiles()
    local forward_tile = character:get_tile(character:facing(), 1)
    local tiles = {}

    if forward_tile then
      tiles[#tiles + 1] = filter_bat_tile(forward_tile)
      tiles[#tiles + 1] = filter_bat_tile(forward_tile:get_tile(Direction.Up, 1))
      tiles[#tiles + 1] = filter_bat_tile(forward_tile:get_tile(Direction.Down, 1))
    end

    tiles[#tiles + 1] = filter_bat_tile(character:get_tile(Direction.Up, 1))
    tiles[#tiles + 1] = filter_bat_tile(character:get_tile(Direction.Down, 1))

    -- remove random tiles until we're under the limit
    local max_bats = RANK_TO_BAT_COUNT[character:rank()]

    while #tiles > max_bats do
      local index = math.random(#tiles)

      -- swap remove
      tiles[index] = tiles[#tiles]
      tiles[#tiles] = nil
    end

    return tiles
  end

  local function spawn_bat(spawn_tile)
    local bat = Obstacle.new(character:team())
    bat:set_facing(character:facing())
    bat:set_texture(BAT_TEXTURE)
    bat:ignore_hole_tiles()
    bat:ignore_negative_tile_effects()
    bat:enable_sharing_tile()
    bat:set_health(RANK_TO_BAT_HP[character:rank()]())
    bat:set_height(36)

    bat:set_hit_props(
      HitProps.new(
        RANK_TO_BAT_DAMAGE[character:rank()],
        Hit.Flinch | Hit.Flash,
        Element.None,
        bat:context()
      )
    )

    local bat_anim = bat:animation()
    bat_anim:load(BAT_ANIM_PATH)
    bat_anim:set_state("DEFAULT")

    local completed_intro = false
    bat_anim:on_complete(function()
      completed_intro = true

      bat_anim:set_state("DEFAULT")
      bat_anim:set_playback(Playback.Loop)
    end)

    local changed_direction = false
    local move_direction = character:facing()
    local move_duration =
        RANK_TO_BAT_MOVE_DURATION[character:rank()]
        + math.random(0, 1)

    local time = 0

    bat.on_update_func = function()
      bat:attack_tile()

      time = time + 1

      Resources.play_audio(FLAP_SFX, AudioBehavior.NoOverlap)

      if not completed_intro or bat:is_moving() then
        return
      end

      local current_tile = bat:current_tile()

      if not changed_direction then
        Field.find_characters(function(c)
          if not c:hittable() or c:is_team(bat:team()) then
            return false
          end

          local tile = c:current_tile()

          if tile:x() ~= current_tile:x() or tile:y() == current_tile:y() then
            return false
          end

          changed_direction = true

          if tile:y() - current_tile:y() < 0 then
            move_direction = Direction.Up
          else
            move_direction = Direction.Down
          end

          return false
        end)
      end

      local next_tile = bat:get_tile(move_direction, 1)

      if not next_tile then
        bat:erase()
        return
      end

      bat:slide(next_tile, move_duration)
    end

    bat.on_collision_func = function()
      bat:delete()
    end

    bat.on_delete_func = function()
      local movement_offset = bat:movement_offset()
      bat:erase()

      local explosion = Artifact.new()
      explosion:set_layer(-1)
      explosion:set_offset(movement_offset.x, movement_offset.y)
      explosion:set_texture(BAT_EXPLOSION_TEXTURE)

      local explosion_anim = explosion:animation()
      explosion_anim:load(BAT_EXPLOSION_ANIM_PATH)
      explosion_anim:set_state("DEFAULT")
      explosion_anim:on_complete(function()
        explosion:delete()
      end)

      Field.spawn(explosion, bat:current_tile())
    end

    bat.can_move_to_func = function()
      return true
    end

    Field.spawn(bat, spawn_tile)
  end

  return function()
    local action = Action.new(character, "SPREAD_WINGS_START")
    action:set_lockout(ActionLockout.new_sequence())
    action:create_step()

    action.on_execute_func = function()
      Resources.play_audio(SHADEMAN_WINGS_SFX)

      local spawn_tiles = resolve_bat_tiles()

      -- spawn poof
      for _, tile in ipairs(spawn_tiles) do
        local poof = bn_assets.ParticlePoof.new()
        Field.spawn(poof, tile)
      end

      character:set_counterable(true)
      animation:on_complete(function()
        character:set_counterable(false)

        -- spawn bats
        for _, tile in ipairs(spawn_tiles) do
          spawn_bat(tile)
        end

        animation:set_state("SPREAD_WINGS", { { 1, 36 } })
        animation:on_complete(function()
          animation:set_state("SPREAD_WINGS_END")
          animation:on_complete(function()
            action:end_action()
          end)
        end)
      end)
    end

    action.on_action_end_func = function()
      character:set_counterable(false)
    end

    return action
  end
end

---@param character Entity
local function spawn_noise(character)
  Resources.play_audio(CRUSH_NOISE_SFX)

  local spell = Spell.new(character:team())
  spell:set_elevation(18)
  spell:set_facing(character:facing())
  spell:set_texture(TEXTURE)

  local animation = spell:animation()
  animation:load(ANIM_PATH)
  animation:set_state("CRUSH_NOISE")
  animation:set_playback(Playback.Loop)

  local loops = 0
  animation:on_complete(function()
    loops = loops + 1

    if loops > 12 then
      spell:delete()
    end
  end)

  local flag = Hit.Paralyze

  if character:rank() ~= Rank.V1 and math.random(2) == 1 then
    flag = Hit.Confuse
  end

  spell:set_hit_props(
    HitProps.new(
      RANK_TO_BAT_DAMAGE[character:rank()],
      flag | Hit.PierceInvis,
      Element.None,
      character:context()
    )
  )

  local active = true

  ---@param tile Tile?
  local function attack_tile(tile)
    if tile then
      spell:attack_tile(tile)
      tile:set_highlight(Highlight.Solid)
    end
  end

  spell.on_update_func = function()
    if not active then
      return
    end

    attack_tile(spell:get_tile(spell:facing(), 1))
    local junction_tile = spell:get_tile(spell:facing(), 2)

    if junction_tile then
      attack_tile(junction_tile)
      attack_tile(junction_tile:get_tile(Direction.Up, 1))
      attack_tile(junction_tile:get_tile(Direction.Down, 1))
    end
  end

  spell.on_collision_func = function()
    active = false
  end

  Field.spawn(spell, character:current_tile())

  return spell
end

---@param character Entity
local function create_noise_factory(character)
  local animation = character:animation()

  local reserved_exclude_list = { character:id() }

  local function find_dest_tile()
    if discombobulated(character) then
      return
    end

    local tiles = Ai.find_setup_tiles(
      character,
      function(entity, suggest)
        local direction = character:facing_away()
        suggest(entity:get_tile(direction, 1))

        local junction_tile = entity:get_tile(direction, 2)

        if junction_tile then
          suggest(junction_tile)
          suggest(junction_tile:get_tile(Direction.Up, 1))
          suggest(junction_tile:get_tile(Direction.Down, 1))
        end
      end,
      function(tile)
        local ahead = tile:get_tile(character:facing(), 2)
        return
            not tile:is_edge() and
            ahead ~= nil and
            not ahead:is_edge() and
            not tile:is_reserved(reserved_exclude_list)
      end
    )

    if #tiles > 0 then
      return tiles[math.random(#tiles)]
    end
  end

  return function()
    local action = Action.new(character)
    action:set_lockout(ActionLockout.new_sequence())
    action:allow_auto_tile_reservation(false)

    local spell
    local original_tile = character:current_tile()

    local setup_step = action:create_step()
    setup_step.on_update_func = function()
      setup_step.on_update_func = nil

      local tile = find_dest_tile()

      if not tile or tile == character:current_tile() then
        setup_step:complete_step()
        return
      end

      animation:set_state("CHARACTER_MOVE")
      animation:on_complete(function()
        original_tile = character:current_tile()

        tile:add_entity(character)

        animation:set_state("CHARACTER_MOVE")
        animation:set_playback(Playback.Reverse)
        animation:on_complete(function()
          setup_step:complete_step()
        end)
      end)
    end

    local noise_step = action:create_step()
    noise_step.on_update_func = function()
      -- warn until the noise spawns
      noise_step.on_update_func = function()
        local function warn_tile(tile)
          if tile then
            tile:set_highlight(Highlight.Flash)
          end
        end

        local facing = character:facing()
        warn_tile(character:get_tile(facing, 1))

        local junction_tile = character:get_tile(facing, 2)

        if junction_tile then
          warn_tile(junction_tile)
          warn_tile(junction_tile:get_tile(Direction.Up, 1))
          warn_tile(junction_tile:get_tile(Direction.Down, 1))
        end
      end

      character:set_counterable(true)
      Resources.play_audio(SHADEMAN_WINGS_SFX)

      animation:set_state("SPREAD_WINGS_START")
      animation:on_complete(function()
        character:set_counterable(false)

        -- stop warning
        noise_step.on_update_func = nil

        spell = spawn_noise(character)

        animation:set_state("SPREAD_WINGS", { { 1, 80 } })
        animation:on_complete(function()
          animation:set_state("SPREAD_WINGS_END")
          animation:on_complete(function()
            noise_step:complete_step()
          end)
        end)
      end)
    end

    local return_step = action:create_step()
    return_step.on_update_func = function()
      return_step.on_update_func = nil

      if character:current_tile() == original_tile then
        return_step:complete_step()
        return
      end

      animation:set_state("CHARACTER_MOVE")
      animation:on_complete(function()
        original_tile:add_entity(character)

        animation:set_state("CHARACTER_MOVE")
        animation:set_playback(Playback.Reverse)
        animation:on_complete(function()
          return_step:complete_step()
        end)
      end)
    end

    action.on_action_end_func = function()
      character:set_counterable(false)
      original_tile:add_entity(character)

      if spell then
        spell:delete()
      end
    end

    return action
  end
end

---@param entity Entity
local function mash_check(entity)
  return Player.from(entity) ~= nil and (
    entity:input_has(Input.Pressed.Up) or
    entity:input_has(Input.Pressed.Down) or
    entity:input_has(Input.Pressed.Left) or
    entity:input_has(Input.Pressed.Right)
  )
end

---@param character Entity
local function create_drain_factory(character)
  local reserved_exclude_list = { character:id() }

  local function find_dest_tile()
    local tiles = Ai.find_setup_tiles(
      character,
      function(entity, suggest)
        suggest(entity:get_tile(entity:facing(), 1))
        suggest(entity:get_tile(entity:facing(), -1))
      end,
      function(tile)
        return not tile:is_edge() and not tile:is_reserved(reserved_exclude_list)
      end
    )

    if #tiles > 0 then
      return tiles[math.random(#tiles)]
    end
  end

  local function tile_has_enemies(tile)
    if not tile then
      return false
    end

    local has_enemy = false
    tile:find_characters(function(other)
      if not other:is_team(character:team()) and other:hittable() then
        has_enemy = true
      end

      return false
    end)

    return has_enemy
  end

  local function face_enemies()
    if tile_has_enemies(character:get_tile(character:facing(), 1)) then
      -- keep facing the same direction
    elseif tile_has_enemies(character:get_tile(character:facing_away(), 1)) then
      character:set_facing(character:facing_away())
    end
  end

  local animation = character:animation()

  return function()
    if character:health() > character:max_health() // 2 then
      return
    end

    if discombobulated(character) then
      return
    end

    local action = Action.new(character)
    action:set_lockout(ActionLockout.new_sequence())
    action:allow_auto_tile_reservation(false)

    local original_tile = character:current_tile()
    local original_facing = character:facing()

    local setup_step = action:create_step()
    setup_step.on_update_func = function()
      setup_step.on_update_func = nil

      local tile = find_dest_tile()

      if not tile or tile == character:current_tile() then
        setup_step:complete_step()
        return
      end

      animation:set_state("CHARACTER_MOVE")
      animation:on_complete(function()
        original_tile = character:current_tile()
        original_facing = character:facing()

        tile:add_entity(character)
        face_enemies()

        animation:set_state("SHADE_DRAIN_START")
        animation:on_frame(8, function()
          Resources.play_audio(SHADEMAN_WINGS_SFX)
          character:set_counterable(true)
        end)

        animation:on_complete(function()
          character:set_counterable(false)
          setup_step:complete_step()
        end)
      end)
    end


    local drain_step = action:create_step()
    local DRAIN_INTERVAL = 30
    local time = 0
    local mashes = 0

    local hit_props = HitProps.new(
      RANK_TO_DRAIN_DAMAGE[character:rank()],
      Hit.Cage | Hit.NoCounter | Hit.Drain,
      Element.None,
      character:context()
    )
    hit_props.status_durations[Hit.Cage] = DRAIN_INTERVAL + 1

    drain_step.on_update_func = function()
      -- make sure there's a tile ahead to drain from
      local ahead = character:get_tile(character:facing(), 1)

      if not ahead then
        drain_step:complete_step()
        return
      end

      -- make sure the tile has enemies and check for mashing
      local has_enemy = false
      ahead:find_characters(function(other)
        if other:is_team(character:team()) or not other:hittable() then
          return false
        end

        has_enemy = true

        if mash_check(other) then
          mashes = mashes + 1
        end

        return false
      end)

      if not has_enemy or mashes >= 20 then
        drain_step:complete_step()
        return
      end

      character:set_color(Color.mix(DRAIN_COLOR, BLACK, time % DRAIN_INTERVAL / DRAIN_INTERVAL))

      -- see if we should drain enemies
      local should_drain = time % DRAIN_INTERVAL == 0
      time = time + 1

      if not should_drain then
        return
      end

      local drained = time // DRAIN_INTERVAL

      if drained >= 6 then
        drain_step:complete_step()
        return
      end

      -- drain
      Resources.play_audio(DRAIN_SFX)

      ahead:find_characters(function(other)
        if other:is_team(character:team()) or not other:hittable() then
          return false
        end

        other:hit(hit_props)
        character:set_health(character:health() + hit_props.damage)

        return false
      end)

      -- update animation
      if drained == 0 then
        animation:set_state("SHADE_DRAIN")
        character:set_layer(-3)
      end
    end

    local return_step = action:create_step()
    return_step.on_update_func = function()
      return_step.on_update_func = nil

      character:set_layer(0)

      if character:current_tile() == original_tile then
        return_step:complete_step()
        return
      end

      animation:set_state("SHADE_DRAIN_END")
      animation:on_complete(function()
        original_tile:add_entity(character)
        character:set_facing(original_facing)

        animation:set_state("CHARACTER_MOVE")
        animation:set_playback(Playback.Reverse)
        animation:on_complete(function()
          return_step:complete_step()
        end)
      end)
    end

    action.on_action_end_func = function()
      character:set_counterable(false)
      original_tile:add_entity(character)
      character:set_facing(original_facing)
      character:set_layer(0)
    end

    return action
  end
end

---@param character Entity
function character_init(character)
  if character:rank() == Rank.V1 then
    character:set_name("ShadeMan")
  else
    character:set_name("ShadeMn")
  end

  character:set_height(72)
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

  character.on_spawn_func = function()
    spawn_contact_spell(
      character,
      HitProps.new(
        RANK_TO_CONTACT_DAMAGE[rank],
        Hit.Flinch | Hit.Flash,
        Element.None,
        character:context()
      )
    )
  end

  -- AI

  local ai = Ai.new_ai(character)

  local random_movement_factory = create_random_move_factory(character)
  local claw_factory = create_claw_factory(character)
  local bat_factory = create_bat_factory(character)

  local bat_plan = ai:create_plan()
  bat_plan:set_weight(2)
  bat_plan:set_action_iter_factory(function()
    return Ai.IteratorLib.chain(
      Ai.IteratorLib.take(math.random(2, 3), random_movement_factory),
      Ai.IteratorLib.take(1, claw_factory),
      Ai.IteratorLib.take(1, bat_factory)
    )
  end)

  local noise_factory = create_noise_factory(character)
  local drain_factory = create_drain_factory(character)

  local crush_noise_plan = ai:create_plan()
  crush_noise_plan:set_weight(1)
  crush_noise_plan:set_action_iter_factory(function()
    return Ai.IteratorLib.chain(
      Ai.IteratorLib.take(math.random(0, 3), random_movement_factory),
      Ai.IteratorLib.take(1, noise_factory),
      Ai.IteratorLib.take(1, drain_factory)
    )
  end)
end
