---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = Resources.load_texture("battle.grayscale.png")
local ANIM_PATH = "battle.animation"

local BOMB_TEXTURE = bn_assets.load_texture("bomb.png")
local BOMB_SHADOW_TEXTURE = bn_assets.load_texture("bomb_shadow.png")
local BOMB_ANIM_PATH = bn_assets.fetch_animation_path("bomb.animation")

local EXPLOSION_TEXTURE = bn_assets.load_texture("bugtank_explosion.grayscale.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("bugtank_explosion.animation")

local FIRE_SFX = bn_assets.load_audio("canguard.ogg")
local EXPLOSION_SFX = bn_assets.load_audio("explosion_defeatedboss.ogg")

---@class _BattleNetwork5.Bugtank.Data
---@field attack number
---@field attack_flags Hit
---@field attack_palette string
---@field slide_time number

---@param data _BattleNetwork5.Bugtank.Data
---@param tile Tile
local function spawn_explosion(data, tile)
  Resources.play_audio(EXPLOSION_SFX)

  local artifact = Artifact.new()
  artifact:set_texture(EXPLOSION_TEXTURE)
  artifact:set_palette(data.attack_palette)
  artifact:set_layer(-3)

  local animation = artifact:animation()
  animation:load(EXPLOSION_ANIM_PATH)
  animation:set_state("DEFAULT")

  animation:on_complete(function()
    artifact:delete()
  end)

  Field.spawn(artifact, tile)
end

---@param character Entity
---@param data _BattleNetwork5.Bugtank.Data
local function spawn_bomb(character, data)
  local enemies = Field.find_characters(function(e)
    return e:hittable() and not e:is_team(character:team()) and e:id() ~= character:id()
  end)

  if #enemies == 0 then
    return
  end

  local spawn_tile = character:current_tile()
  local target_tile = enemies[math.random(#enemies)]:current_tile()
  local target_tiles = { target_tile }
  target_tiles[#target_tiles + 1] = target_tile:get_tile(Direction.Up, 1)
  target_tiles[#target_tiles + 1] = target_tile:get_tile(Direction.Down, 1)

  local spell = Spell.new(character:team())
  spell:set_facing(character:facing())
  spell:set_hit_props(HitProps.new(
    data.attack,
    Hit.PierceGround | Hit.Flinch | Hit.Flash | data.attack_flags,
    Element.None,
    character:context()
  ))

  spell:set_texture(BOMB_TEXTURE)
  spell:set_shadow(BOMB_SHADOW_TEXTURE)

  local animation = spell:animation()
  animation:load(BOMB_ANIM_PATH)
  animation:set_state("BEETANK")
  animation:set_playback(Playback.Loop)

  -- jump on spawn
  local lifetime = 0
  spell.on_spawn_func = function()
    local distance = math.abs(target_tile:x() - spawn_tile:x()) + 1
    lifetime = 10 * distance + 4
    spell:jump(target_tile, 12 * distance, lifetime)
  end

  -- resolve offset
  local offset_x = 26
  local elevation = 32

  if spell:facing() == Direction.Left then
    offset_x = -offset_x
  end

  spell:set_offset(offset_x, elevation)

  local time = 0
  spell.on_update_func = function()
    for _, tile in ipairs(target_tiles) do
      tile:set_highlight(Highlight.Flash)
    end

    -- update offset
    time = time + 1

    local progress = time / lifetime
    local m = 1 - progress
    spell:set_offset(offset_x * m, 0)
    spell:set_elevation(elevation * m)

    if spell:is_moving() then
      return
    end

    -- attack and spawn explosions
    for _, tile in ipairs(target_tiles) do
      if tile:is_walkable() then
        spawn_explosion(data, tile)
      end

      if tile:is_walkable() or tile == target_tile then
        spell:attack_tile()
      end
    end

    spell:delete()
  end

  Field.spawn(spell, spawn_tile)
end

---@param character Entity
---@param data _BattleNetwork5.Bugtank.Data
local function create_attack_action(character, data)
  local action = Action.new(character, "ATTACK")
  action:set_lockout(ActionLockout.new_sequence())

  local remaining_time = 80
  local step = action:create_step()
  step.on_update_func = function()
    if remaining_time > 0 then
      remaining_time = remaining_time - 1
    else
      step:complete_step()
    end
  end

  action.on_execute_func = function()
    character:set_counterable(true)
    Resources.play_audio(FIRE_SFX)
    spawn_bomb(character, data)
  end

  action.on_animation_end_func = function()
    character:set_counterable(false)
  end

  action.on_action_end_func = function()
    character:set_counterable(false)
  end

  return action
end

---@param character Entity
---@param data _BattleNetwork5.Bugtank.Data
return function(character, data)
  character:set_texture(TEXTURE)
  character:load_animation(ANIM_PATH)
  character:set_height(27)

  character:add_aux_prop(StandardEnemyAux.new())

  local animation = character:animation()

  animation:set_state("IDLE")

  local start_delay = 40
  local remaining_movements = math.random(3, 6)

  local move_direction = Direction.Down

  character.on_update_func = function()
    if start_delay > 0 then
      start_delay = start_delay - 1
    end

    if character:is_moving() or character:has_actions() then
      return
    end

    remaining_movements = remaining_movements - 1

    if remaining_movements <= 0 then
      character:queue_action(create_attack_action(character, data))
      remaining_movements = math.random(3, 6)
      return
    end

    local next_tile = character:get_tile(move_direction, 1)

    if not next_tile or not character:can_move_to(next_tile) then
      move_direction = Direction.reverse(move_direction)
      next_tile = character:get_tile(move_direction, 1)
    end

    if not next_tile or not character:can_move_to(next_tile) then
      return
    end

    character:slide(next_tile, data.slide_time)

    if animation:state() ~= "MOVE" then
      animation:set_state("MOVE")
      animation:set_playback(Playback.Loop)
    end
  end
end
