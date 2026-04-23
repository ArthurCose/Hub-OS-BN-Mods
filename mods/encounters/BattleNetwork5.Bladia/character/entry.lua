---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"

local SWING_SFX = bn_assets.load_audio("thawk_swing.ogg")
local SHAKE_SFX = bn_assets.load_audio("dragon5.ogg")

local SLASH_TEXTURE = Resources.load_texture("dark_slash.png")
local SLASH_ANIM_PATH = "dark_slash.animation"

local GUARD_SFX = bn_assets.load_audio("guard.ogg")
local SHIELD_IMPACT_TEXTURE = bn_assets.load_texture("shield_impact.png")
local SHIELD_IMPACT_ANIM_PATH = bn_assets.fetch_animation_path("shield_impact.animation")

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
  [Rank.V1] = 200,
  [Rank.V2] = 230,
  [Rank.V3] = 230,
  [Rank.V4] = 300,
  [Rank.V5] = 340,
  [Rank.V6] = 400,
})

local RANK_TO_DAMAGE = apply_additional_ranks({
  [Rank.V1] = 50,
  [Rank.V2] = 80,
  [Rank.V3] = 120,
  [Rank.V4] = 160,
  [Rank.V5] = 200,
  [Rank.V6] = 250,
})

local RANK_TO_ATTACK_DELAY = apply_additional_ranks({
  [Rank.V1] = 60,
  [Rank.V2] = 55,
  [Rank.V3] = 50,
  [Rank.V4] = 45,
  [Rank.V5] = 40,
  [Rank.V6] = 35,
})

local RANK_TO_ATTACK_ENDLAG = apply_additional_ranks({
  [Rank.V1] = 81,
  [Rank.V2] = 72,
  [Rank.V3] = 63,
  [Rank.V4] = 54,
  [Rank.V5] = 45,
  [Rank.V6] = 34,
})

local RANK_TO_MOVE_DELAY = apply_additional_ranks({
  [Rank.V1] = 244,
  [Rank.V2] = 224,
  [Rank.V3] = 204,
  [Rank.V4] = 184,
  [Rank.V5] = 174,
  [Rank.V6] = 164,
})

local RANK_TO_SPAWNED_IDLE = apply_additional_ranks({
  [Rank.V1] = 156,
  [Rank.V2] = 147,
  [Rank.V3] = 138,
  [Rank.V4] = 129,
  [Rank.V5] = 120,
  [Rank.V6] = 111,
})

local RANK_TO_PALETTE = apply_additional_ranks({
  [Rank.V1] = Resources.load_texture("v1.palette.png"),
  [Rank.V2] = Resources.load_texture("v2.palette.png"),
  [Rank.V3] = Resources.load_texture("v3.palette.png"),
  [Rank.V4] = Resources.load_texture("v4.palette.png"),
  [Rank.V5] = Resources.load_texture("v5.palette.png"),
  [Rank.V6] = Resources.load_texture("v6.palette.png"),
})


---@param character Entity
local function create_movement_action(character)
  local action = Action.new(character)
  action:set_lockout(ActionLockout.new_sequence())


  action.on_execute_func = function()
    local tiles = Field.find_tiles(function(tile)
      if not character:can_move_to(tile) or character:current_tile() == tile then
        return false
      end

      local tile_behind = tile:get_tile(Direction.reverse(tile:facing()), 1)

      return not tile_behind or tile_behind:is_edge()
    end)

    if #tiles == 0 then
      action:end_action()
      return
    end

    local target_tile = tiles[math.random(#tiles)]
    target_tile:reserve_for(character)

    local current_tile = character:current_tile()
    local start_poof = bn_assets.MobMove.new("BIG_END")
    start_poof:set_offset(0, -character:height() // 2)
    Field.spawn(start_poof, current_tile)

    start_poof.on_spawn_func = function()
      target_tile:add_entity(character)
      target_tile:remove_entity(character)
      target_tile:remove_reservation_for(character)
      character:set_facing(target_tile:facing())
    end
  end

  local step = action:create_step()
  local remaining_time = 36
  step.on_update_func = function()
    if remaining_time == 4 then
      local end_poof = bn_assets.MobMove.new("BIG_START")
      end_poof:set_offset(0, -character:height() // 2)
      Field.spawn(end_poof, character:current_tile())
    end

    if remaining_time > 0 then
      remaining_time = remaining_time - 1
      return
    end

    step:complete_step()
  end

  action.on_action_end_func = function()
    character:current_tile():add_entity(character)
  end

  return action
end

---@param character Entity
local function create_hit_props(character)
  return HitProps.new(
    RANK_TO_DAMAGE[character:rank()] or RANK_TO_DAMAGE[Rank.V1],
    Hit.PierceGround | Hit.PierceGuard | Hit.Flinch | Hit.Flash,
    Element.None,
    Element.Sword,
    character:context()
  )
end

local function spawn_slash_artifact(tile)
  local artifact = Artifact.new()
  artifact:set_texture(SLASH_TEXTURE)

  local animation = artifact:animation()
  animation:load(SLASH_ANIM_PATH)
  animation:set_state("DEFAULT")
  animation:on_frame(3, function()
    Resources.play_audio(SHAKE_SFX)
  end)
  animation:on_complete(function()
    artifact:delete()
  end)

  Field.spawn(artifact, tile)
end

---@param character Entity
local function create_attack_action(character)
  local action = Action.new(character, "COUNTERABLE")
  action:set_lockout(ActionLockout.new_sequence())

  local rank = character:rank()
  local attack_delay = RANK_TO_ATTACK_DELAY[rank] or RANK_TO_ATTACK_DELAY[Rank.V1]
  local attack_endlag = RANK_TO_ATTACK_ENDLAG[rank] or RANK_TO_ATTACK_ENDLAG[Rank.V1]
  local animation = character:animation()

  local counterable_step = action:create_step()
  local attack_step = action:create_step()

  ---@type Tile
  local target_tile
  ---@type Tile[]
  local target_tiles = {}

  counterable_step.on_update_func = function()
    for _, tile in ipairs(target_tiles) do
      if not tile:is_edge() then
        tile:set_highlight(Highlight.Flash)
      end
    end

    if attack_delay > 0 then
      attack_delay = attack_delay - 1
      return
    end

    counterable_step:complete_step()
    character:set_counterable(false)

    Resources.play_audio(SWING_SFX)

    animation:set_state("ATTACK")
    animation:on_frame(3, function()
      local spell = Spell.new(character:team())
      spell:set_hit_props(create_hit_props(character))

      for _, tile in ipairs(target_tiles) do
        if not tile:is_edge() then
          spell:attack_tile(tile)
          tile:set_state(TileState.Cracked)
        end
      end

      -- attack the tile where the sword lands
      local tile_ahead = character:get_tile(character:facing(), 1)

      if tile_ahead then
        spell:attack_tile(tile_ahead)
      end

      spell:delete()

      spawn_slash_artifact(target_tile)
      Field.shake(5, 30)
    end)
    animation:on_complete(function()
      attack_step:complete_step()
    end)
  end

  local endlag_step = action:create_step()
  endlag_step.on_update_func = function()
    if attack_endlag > 0 then
      attack_endlag = attack_endlag - 1
      return
    end

    endlag_step:complete_step()
  end

  action.on_execute_func = function()
    character:set_counterable(true)

    character:queue_action(create_movement_action(character))

    animation:on_complete(function()
      local is_ahead
      local x = character:current_tile():x()

      if character:facing() == Direction.Left then
        is_ahead = function(e)
          return e:current_tile():x() < x
        end
      else
        is_ahead = function(e)
          return e:current_tile():x() > x
        end
      end

      local entities = Field.find_nearest_characters(character, function(o)
        return o:hittable() and not character:is_team(o:team()) and is_ahead(o)
      end)

      local target = entities[1]

      if not target then
        action:end_action()
        return
      end

      target_tile = target:current_tile()
      target_tiles[1] = target_tile
      target_tiles[#target_tiles + 1] = target_tile:get_tile(Direction.Up, 1)
      target_tiles[#target_tiles + 1] = target_tile:get_tile(Direction.Down, 1)
    end)
  end

  action.can_move_to_func = function()
    return false
  end

  return action
end

---@param character Entity
function character_init(character)
  local rank = character:rank()

  character:set_name("Bladia")
  character:set_height(48)
  character:set_health(RANK_TO_HP[rank] or RANK_TO_HP[Rank.V1])

  character:set_texture(TEXTURE)
  character:set_palette(RANK_TO_PALETTE[rank] or RANK_TO_PALETTE[Rank.V1])

  local animation = character:animation()
  animation:load(ANIM_PATH)

  -- defenses
  character:ignore_negative_tile_effects()
  character:add_aux_prop(StandardEnemyAux.new())

  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
  local blocking = false
  defense_rule.defense_func = function(defense, attacker, defender, hit_props)
    if not blocking then
      return
    end

    if hit_props.flags & (Hit.Drain | Hit.PierceGuard) ~= 0 then
      return
    end

    defense:block_damage()

    Resources.play_audio(GUARD_SFX)

    -- spawn particle
    local artifact = Artifact.new()
    artifact:set_layer(-5)
    artifact:set_texture(SHIELD_IMPACT_TEXTURE)

    local particle_anim = artifact:animation()
    particle_anim:load(SHIELD_IMPACT_ANIM_PATH)
    particle_anim:set_state("DEFAULT")
    particle_anim:on_complete(function()
      artifact:delete()
    end)

    local sprite = artifact:sprite()
    local height = character:height()

    sprite:set_offset(
      math.random(-32, 32),
      math.random(-height, -height * .2)
    )

    Field.spawn(artifact, character:current_tile())
  end
  character:add_defense_rule(defense_rule)

  -- blocking logic, this isn't implemented as an action, as the attack can cancel it
  local started_block = false
  local function start_blocking()
    if started_block then
      return
    end

    started_block = true

    animation:set_state("BLOCK")
    animation:on_frame(2, function()
      blocking = true
    end)

    local end_block = function()
      started_block = false
      blocking = false
    end
    animation:on_complete(function()
      end_block()
      character:set_idle()
    end)
    animation:on_interrupt(end_block)
  end

  -- idle
  character.on_idle_func = function()
    if not character:deleted() then
      animation:set_state("IDLE")
      animation:set_playback(Playback.Loop)
    end
  end
  character:set_idle()

  local default_idle_time = RANK_TO_MOVE_DELAY[rank] or RANK_TO_MOVE_DELAY[Rank.V1]
  local idle_delay = RANK_TO_SPAWNED_IDLE[rank] or RANK_TO_SPAWNED_IDLE[Rank.V1]

  local attack_detection_installed = {}

  character.on_update_func = function()
    -- detecting attacks for defense
    Field.find_characters(function(entity)
      if entity:deleted() or attack_detection_installed[entity:id()] or character:is_team(entity:team()) then
        return false
      end

      attack_detection_installed[entity:id()] = true

      local aux_prop = AuxProp.new()
          :require_context_start()
          :with_callback(function()
            if
                not character:has_actions() and
                entity:current_tile():y() == character:current_tile():y()
            then
              start_blocking()
            end
          end)
      entity:add_aux_prop(aux_prop)

      -- cleanup
      local character_erase = function()
        entity:remove_aux_prop(aux_prop)
      end
      character:on_erase(character_erase)

      entity:on_erase(function()
        if not character:will_erase_eof() then
          character:remove_on_erase(character_erase)
          attack_detection_installed[entity:id()] = nil
        end
      end)

      return false
    end)

    if character:is_moving() or character:has_actions() then
      return
    end

    -- handle idle
    if idle_delay > 0 then
      idle_delay = idle_delay - 1
      return
    end

    character:queue_action(create_attack_action(character))
    idle_delay = default_idle_time
  end
end
