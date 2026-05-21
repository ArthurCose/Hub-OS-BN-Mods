---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.field_math
local FieldMath = require("dev.konstinople.library.field_math")

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"
local SHADOW_TEXTURE = Resources.load_texture("shadow.png")

local DIVE_AUDIO = Resources.load_audio("dive.ogg")

local DUST_TEXTURE = bn_assets.load_texture("floor_dust.png")
local DUST_ANIM_PATH = bn_assets.fetch_animation_path("floor_dust.animation")

---@generic T
---@param t table<Rank, T>
---@return table<Rank, T>
local function apply_additional_ranks(t)
  t[Rank.Alpha] = t[Rank.V2]
  t[Rank.Beta]  = t[Rank.V3]
  t[Rank.Omega] = t[Rank.V4]
  t[Rank.SP]    = t[Rank.V4]
  t[Rank.EX]    = t[Rank.V5]
  return t
end

local RANK_TO_HP = apply_additional_ranks({
  [Rank.V1] = 100,
  [Rank.V2] = 150,
  [Rank.V3] = 180,
  [Rank.V4] = 200,
  [Rank.V5] = 250,
  [Rank.V6] = 300,
})

local RANK_TO_MOVE_DELAY = apply_additional_ranks({
  [Rank.V1] = 70,
  [Rank.V2] = 60,
  [Rank.V3] = 50,
  -- this is part is made up:
  [Rank.V4] = 40,
  [Rank.V5] = 30,
  [Rank.V6] = 20,
})

local RANK_TO_DAMAGE = apply_additional_ranks({
  [Rank.V1] = 30,
  [Rank.V2] = 50,
  [Rank.V3] = 70,
  [Rank.V4] = 90,
  [Rank.V5] = 120,
  [Rank.V6] = 150,
})

local RANK_TO_ATTACK_DELAY = apply_additional_ranks({
  [Rank.V1] = 40,
  [Rank.V2] = 36,
  [Rank.V3] = 32,
  [Rank.V4] = 28,
  [Rank.V5] = 24,
  [Rank.V6] = 20,
})

local RANK_TO_DIVE_FRAMES = apply_additional_ranks({
  [Rank.V1] = 4,
  [Rank.V2] = 3.5,
  [Rank.V3] = 3,
  [Rank.V4] = 2.5,
  [Rank.V5] = 2,
  [Rank.V6] = 2,
})

local RANK_TO_ATTACK_LOOPS = apply_additional_ranks({
  [Rank.V1] = 2,
  [Rank.V2] = 3,
  [Rank.V3] = 3,
  [Rank.V4] = 4,
  [Rank.V5] = 4,
  [Rank.V6] = 5,
})

local RANK_TO_PALETTE = apply_additional_ranks({
  [Rank.V1] = Resources.load_texture("v1.palette.png"),
  [Rank.V2] = Resources.load_texture("v2.palette.png"),
  [Rank.V3] = Resources.load_texture("v3.palette.png"),
  [Rank.V4] = Resources.load_texture("v4.palette.png"),
  [Rank.V5] = Resources.load_texture("v5.palette.png"),
  [Rank.V6] = Resources.load_texture("v6.palette.png"),
})

local function sign(x)
  if x < 0 then
    return -1
  else
    return 1
  end
end

---@param character Entity
local function generate_is_ahead_fn(character)
  local current_tile = character:current_tile()

  if character:facing() == Direction.Left then
    return function(o)
      local tile = o:current_tile()
      return tile:x() < current_tile:x() and tile:y() == current_tile:y()
    end
  end

  return function(o)
    local tile = o:current_tile()
    return tile:x() > current_tile:x() and tile:y() == current_tile:y()
  end
end

---@param character Entity
local function has_enemies_ahead(character)
  local is_ahead = generate_is_ahead_fn(character)
  local enemies_ahead = false

  Field.find_characters(function(o)
    if o:hittable() and not o:is_team(character:team()) and is_ahead(o) then
      enemies_ahead = true
    end
    return false
  end)

  return enemies_ahead
end

---@param character Entity
---@param tile Tile
local function unconditional_teleport(character, tile, target_elevation)
  if not target_elevation then
    target_elevation = character:elevation()
  end

  local current_tile = character:current_tile()
  local start_poof = bn_assets.MobMove.new("BIG_END")
  start_poof:set_offset(0, -character:elevation() - character:height() // 2)
  Field.spawn(start_poof, current_tile)

  local end_poof = bn_assets.MobMove.new("BIG_END")
  end_poof:set_offset(0, -target_elevation - character:height() // 2)
  Field.spawn(end_poof, tile)

  tile:add_entity(character)
  character:set_facing(tile:facing())
  character:set_elevation(target_elevation)
end

---@param character Entity
local function create_hit_props(character)
  return HitProps.new(
    RANK_TO_DAMAGE[character:rank()] or RANK_TO_DAMAGE[Rank.V1],
    Hit.PierceGuard | Hit.Flinch | Hit.Flash,
    Element.None,
    character:context()
  )
end

---Note: this reserves tiles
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

  Field.spawn(spell, 0, 0)
  return spell
end

---@param action Action
---@param character Entity
local function add_attack_steps(action, character)
  local contact_spell = spawn_contact_spell(character, create_hit_props(character))

  action:on_end(function()
    contact_spell:delete()
  end)

  local animation = character:animation()

  ---@type Tile
  local front_tile
  ---@type Tile[]
  local target_tiles = {}
  local max_dive_time = 0
  local target_offset = 0
  ---@type Tile
  local initial_tile

  local init_step = action:create_step()
  init_step.on_update_func = function()
    animation:set_state("ATTACK_START")
    animation:set_playback(Playback.Loop)

    init_step:complete_step()

    -- resolve target tiles
    local is_ahead = generate_is_ahead_fn(character)
    local nearest = Field.find_nearest_characters(character, function(o)
      return o:hittable() and character:team() ~= o:team() and is_ahead(o)
    end)

    if #nearest == 0 then
      ---@type Tile?
      local next_tile = character:current_tile()

      while next_tile ~= nil do
        front_tile = next_tile

        if not character:is_team(next_tile:team()) then
          break
        end

        next_tile = next_tile:get_tile(character:facing(), 1)
      end
    else
      front_tile = nearest[1]:current_tile()
    end

    target_tiles[1] = front_tile
    target_tiles[#target_tiles + 1] = front_tile:get_tile(character:facing_away(), 1)
    target_tiles[#target_tiles + 1] = front_tile:get_tile(character:facing_away(), 2)

    -- resolve dive offset and time
    local diff = front_tile:x() - character:current_tile():x()
    local dist = math.abs(diff)

    target_offset = (diff - sign(diff) * 0.75) * Tile:width()

    local frames_per_tile = RANK_TO_DIVE_FRAMES[character:rank()] or RANK_TO_DIVE_FRAMES[Rank.V1]
    max_dive_time = math.floor(frames_per_tile * (dist - 1.5))

    initial_tile = character:current_tile()
  end

  local remaining_time = RANK_TO_ATTACK_DELAY[character:rank()]
  local lock_in_step = action:create_step()
  lock_in_step.on_update_func = function()
    if remaining_time > 0 then
      remaining_time = remaining_time - 1
    else
      lock_in_step:complete_step()

      animation:set_state("ATTACK")
      Resources.play_audio(DIVE_AUDIO)

      character:set_counterable(true)
      character:enable_hitbox(true)
    end

    for _, tile in ipairs(target_tiles) do
      if not character:is_team(tile:team()) then
        tile:set_highlight(Highlight.Flash)
      end
    end
  end

  local original_elevation = character:elevation()
  local swoop_step = action:create_step()
  local dive_time = 0
  swoop_step.on_update_func = function()
    if dive_time >= max_dive_time then
      swoop_step:complete_step()

      Field.shake(3, 10)

      -- spawn dust
      local dust = Artifact.new()
      dust:set_texture(DUST_TEXTURE)
      dust:set_facing(character:facing())

      local dust_anim = dust:animation()
      dust_anim:load(DUST_ANIM_PATH)
      dust_anim:set_state("DEFAULT")
      dust_anim:on_complete(function()
        dust:delete()
      end)

      Field.spawn(dust, front_tile)

      -- create a spell to attack tiles immediately
      local spell = Spell.new(character:team())
      spell:set_hit_props(create_hit_props(character))

      -- delete immediately, we don't need it to linger
      spell.on_spawn_func = function()
        spell:delete()
      end

      for _, tile in ipairs(target_tiles) do
        if tile ~= character:current_tile() then
          spell:attack_tile(tile)
        end
      end

      Field.spawn(spell, 0, 0)

      return
    end

    dive_time = dive_time + 1

    local progress = dive_time / max_dive_time

    -- resolve a global position using an offset from the initial tile
    local offset_x = target_offset * progress
    local global_x, global_y = FieldMath.local_to_global(initial_tile, offset_x, 0)

    -- update tile
    local tile = FieldMath.global_to_tile_clamped(global_x, global_y)
    tile:add_entity(character)

    -- update offset
    local relative_x, relative_y = FieldMath.global_to_relative(tile, global_x, global_y)
    character:set_offset(relative_x, relative_y)

    -- update elevation
    character:set_elevation(original_elevation * (1 - math.sin(progress * math.pi * 0.5)))
  end

  local chill_step = action:create_step()
  local chill_time = 0
  chill_step.on_update_func = function()
    if chill_time >= 36 then
      contact_spell:delete()
      chill_step:complete_step()
      return
    end

    if chill_time == 16 then
      character:set_counterable(false)
    end

    chill_time = chill_time + 1
  end
end

---@param action Action
---@param character Entity
local function add_reset_step(action, character)
  local original_elevation = character:elevation()
  local reserved_exclude_list = { character:id() }

  local reset_step = action:create_step()
  reset_step.on_update_func = function()
    reset_step:complete_step()

    local tiles = {}

    ---@param tile Tile
    ---@param direction Direction
    local function test_tile(tile, direction)
      if tile:team() ~= character:team() and tile:team() ~= Team.Other then
        return false
      end

      if tile:facing() ~= direction then
        return false
      end

      if tile:is_reserved(reserved_exclude_list) then
        return false
      end

      -- test for enemies ahead
      ---@type Tile?
      local next_tile = tile

      while next_tile ~= nil do
        next_tile = next_tile:get_tile(direction, 1)

        if not next_tile then
          break
        end

        local has_enemies = false

        next_tile:find_characters(function(o)
          if character:hittable() and not character:is_team(o:team()) then
            has_enemies = true
          end

          return false
        end)

        if has_enemies then
          return true
        end
      end

      return false
    end

    for y = 1, Field.height() - 2 do
      for x = 1, Field.width() - 2 do
        local tile = Field.tile_at(x, y)

        if tile and test_tile(tile, Direction.Right) then
          tiles[#tiles + 1] = tile
          break
        end
      end

      for x = Field.width() - 2, 1, -1 do
        local tile = Field.tile_at(x, y)

        if tile and test_tile(tile, Direction.Left) then
          tiles[#tiles + 1] = tile
          break
        end
      end
    end

    if #tiles == 0 then
      action:end_action()
      return
    end

    local tile = tiles[math.random(#tiles)]
    unconditional_teleport(character, tile, original_elevation)
    character:enable_hitbox(false)
    character:set_offset(0, 0)
  end
end

---@param character Entity
local function create_attack_action(character)
  local action = Action.new(character)
  action:set_lockout(ActionLockout.new_sequence())
  action:allow_auto_tile_reservation(false)

  local original_tile = character:current_tile()
  local original_elevation = character:elevation()

  local total_steps = RANK_TO_ATTACK_LOOPS[character:rank()] or RANK_TO_ATTACK_LOOPS[Rank.V1]

  for i = 1, total_steps do
    add_attack_steps(action, character)

    if i ~= total_steps then
      add_reset_step(action, character)
    end
  end

  action.on_action_end_func = function()
    if character:deleted() then
      return
    end

    unconditional_teleport(character, original_tile, original_elevation)
    character:enable_hitbox(false)
    character:set_offset(0, 0)
  end

  action.can_move_to_func = function()
    return false
  end

  return action
end

---@param character Entity
function character_init(character)
  local rank = character:rank()

  character:set_name("TinHawk")
  character:set_height(48)
  character:set_elevation(40)
  character:set_layer(-1)
  character:set_health(RANK_TO_HP[rank] or RANK_TO_HP[Rank.V1])

  character:set_texture(TEXTURE)
  character:set_shadow(SHADOW_TEXTURE)
  character:set_palette(RANK_TO_PALETTE[rank] or RANK_TO_PALETTE[Rank.V1])

  character:load_animation(ANIM_PATH)

  -- defenses
  character:ignore_hole_tiles(true)
  character:ignore_negative_tile_effects(true)
  character:enable_hitbox(false)

  character:add_aux_prop(StandardEnemyAux.new())

  local animation = character:animation()

  character.on_idle_func = function()
    if not character:deleted() then
      animation:set_state("IDLE")
      animation:set_playback(Playback.Loop)
    end
  end
  character:set_idle()

  local default_idle_time = RANK_TO_MOVE_DELAY[rank] or RANK_TO_MOVE_DELAY[Rank.V1]
  local idle_delay = default_idle_time
  local attacked = true

  character.on_update_func = function()
    if character:is_moving() or character:has_actions() then
      return
    end

    -- try attacking
    if not attacked and has_enemies_ahead(character) then
      character:queue_action(create_attack_action(character))
      attacked = true
      idle_delay = default_idle_time
      return
    end

    -- handle idle
    if idle_delay > 0 then
      idle_delay = idle_delay - 1
      return
    end

    -- we can try attacking again just before we move, even if we've already attacked
    if attacked and has_enemies_ahead(character) then
      character:queue_action(create_attack_action(character))
      attacked = true
      idle_delay = default_idle_time
      return
    end

    -- try moving
    local current_tile = character:current_tile()
    local valid_tiles = Field.find_tiles(function(tile)
      if tile == current_tile or not character:can_move_to(tile) or tile:state() == TileState.Void then
        return false
      end

      if math.abs(tile:y() - current_tile:y()) > 1 then
        return false
      end

      local tile_behind = tile:get_tile(tile:facing(), -1)

      return
          not tile_behind or
          tile_behind:is_edge() or
          tile_behind:state() == TileState.Void or
          not character:is_team(tile_behind:team())
    end)

    -- prepare to idle whether we move or not
    attacked = false
    idle_delay = default_idle_time

    if #valid_tiles == 0 then
      return
    end

    local next_tile = valid_tiles[math.random(#valid_tiles)]
    unconditional_teleport(character, next_tile)
  end
end
