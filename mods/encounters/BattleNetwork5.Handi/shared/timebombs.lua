local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = bn_assets.load_texture("bn6_timebomb.png")
local ANIM_PATH = bn_assets.fetch_animation_path("bn6_timebomb.animation")

local TICK_SFX = bn_assets.load_audio("timebomb1.ogg")
local READY_SFX = bn_assets.load_audio("timebomb2.ogg")
local EXPLOSION_SFX = bn_assets.load_audio("timebomb3.ogg")

local SPAWN_SFX = bn_assets.load_audio("obstacle_spawn.ogg")

local EXPLOSION_TEXTURE = bn_assets.load_texture("spell_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("spell_explosion.animation")

---@param seed_tile Tile this tile will still be tested by test_fn
---@param test_fn fun(tile: Tile): boolean if this returns true, this function will be called again for unchecked neighbor tiles
local function flood_fill(seed_tile, test_fn)
  -- find tiles using flood fill
  ---@type (Tile?)[]
  local pending_visit = { seed_tile }
  local visited = {}

  while #pending_visit > 0 do
    local popped = pending_visit[#pending_visit]
    pending_visit[#pending_visit] = nil

    if popped and not visited[popped] and test_fn(popped) then
      visited[popped] = true

      -- visit neighbors
      pending_visit[#pending_visit + 1] = popped:get_tile(Direction.Up, 1)
      pending_visit[#pending_visit + 1] = popped:get_tile(Direction.Down, 1)
      pending_visit[#pending_visit + 1] = popped:get_tile(Direction.Left, 1)
      pending_visit[#pending_visit + 1] = popped:get_tile(Direction.Right, 1)
    end
  end
end


---@param hit_props HitProps
---@param tile Tile
local function spawn_explosion(hit_props, tile)
  local spell = Spell.new(Team.Other)
  spell:set_hit_props(hit_props)

  spell.on_update_func = function(self)
    self:attack_tile()
    self:delete()
  end

  Field.spawn(spell, tile)

  local explosion = Artifact.new()
  explosion:set_texture(EXPLOSION_TEXTURE)

  local anim = explosion:animation()
  anim:load(EXPLOSION_ANIM_PATH)
  anim:set_state("DEFAULT")
  anim:on_complete(function()
    explosion:delete()
  end)

  Field.spawn(explosion, tile)
end

---@param bomb Entity
---@param hit_props HitProps
local function create_explosions(bomb, hit_props)
  -- find tiles using flood fill
  local tile_list = {}
  local match_team = bomb:current_tile():team()

  flood_fill(bomb:current_tile(), function(tile)
    if not tile:is_edge() and tile:team() == match_team then
      tile_list[#tile_list + 1] = tile
      return true
    end

    return false
  end)

  -- shuffle tiles, aside from the first tile
  for i = 2, #tile_list - 1 do
    local j = math.random(i, #tile_list)
    tile_list[i], tile_list[j] = tile_list[j], tile_list[i]
  end

  local spell = Spell.new()
  local handler = spell:create_component(Lifetime.ActiveBattle)

  local index = 1

  handler.on_update_func = function(self)
    if index > #tile_list then
      self:eject()
      return
    end

    spawn_explosion(hit_props, tile_list[index])

    index = index + 1
  end
end

---@class _BattleNetwork5.Handi.Timebomb
---@field package _state_prefix string
---@field package _health number
---@field package _height number
---@field package _play_spawn_animation boolean
local TimeBomb = {}
TimeBomb.__index = TimeBomb

---@class _BattleNetwork5.Handi.TimebombLib
local TimeBombLib = {}

---@return _BattleNetwork5.Handi.Timebomb
function TimeBombLib.new_empty()
  local timebomb = {
    _state_prefix = "",
    _health = 1,
    _play_spawn_animation = false,
    _height = 27,
  }
  setmetatable(timebomb, TimeBomb)

  return timebomb
end

---@return _BattleNetwork5.Handi.Timebomb
function TimeBombLib.new_builder()
  local timebomb = TimeBombLib.new_empty()
  timebomb._state_prefix = "TIMEBOMB_"
  timebomb._health = 50

  return timebomb
end

---@return _BattleNetwork5.Handi.Timebomb
function TimeBombLib.new_giga()
  local timebomb = TimeBombLib.new_empty()
  timebomb._state_prefix = "GIGA_"
  timebomb._health = 200
  timebomb._height = 27

  return timebomb
end

---@param health number
function TimeBomb:set_health(health)
  self._health = health
end

local countdown_animator = Animation.new()
countdown_animator:load(ANIM_PATH)

---@param hit_props HitProps
---@param spawn_tile Tile
function TimeBomb:spawn(hit_props, spawn_tile)
  local bomb = Obstacle.new(Team.Other)
  bomb:set_health(self._health)
  bomb:set_height(self._height)
  bomb:set_hit_props(hit_props)

  bomb:add_aux_prop(AuxProp.new():declare_immunity(~Hit.Drag))

  -- instantly delete when hit with a Break hit
  local break_defense = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
  break_defense.defense_func = function(defense, _, defender, hit_props)
    local break_hit = hit_props.element == Element.Break
        or hit_props.secondary_element == Element.Break
        or hit_props.flags & Hit.PierceGuard ~= 0

    if break_hit and not defense:damage_blocked() then
      defender:delete()
    end
  end
  bomb:add_defense_rule(break_defense)

  bomb.can_move_to_func = function(tile)
    return tile:is_walkable() and not tile:is_reserved()
  end

  local bomb_animation = bomb:animation()
  bomb_animation:load(ANIM_PATH)
  bomb_animation:set_state(self._state_prefix .. "IDLE")

  local bomb_sprite = bomb:sprite()
  bomb_sprite:set_texture(TEXTURE)
  bomb_sprite:set_never_flip(true)

  local countdown = bomb:create_node()
  countdown:set_texture(TEXTURE)
  countdown:set_never_flip(true)
  countdown:use_parent_shader(true)

  countdown_animator:set_state("3")
  countdown_animator:apply(countdown)

  local relative_offset = bomb_animation:relative_point("countdown")
  countdown:set_offset(relative_offset.x, relative_offset.y)

  if self._play_spawn_animation then
    bomb.on_spawn_func = function()
      Resources.play_audio(SPAWN_SFX)
    end

    countdown:hide()

    bomb_animation:set_state(self._state_prefix .. "SPAWN")
    bomb_animation:on_complete(function()
      bomb_animation:set_state(self._state_prefix .. "IDLE")

      countdown:reveal()

      bomb:enable_hitbox(true)
    end)
  end

  local time = 0
  bomb.on_update_func = function()
    bomb:attack_tile()

    time = time + 1

    if time % 60 ~= 0 then
      return
    end

    local state_n = 3 - time // 60

    if state_n > 0 then
      Resources.play_audio(TICK_SFX)
    elseif state_n == 0 then
      Resources.play_audio(READY_SFX)

      time = 0
      bomb.on_update_func = function()
        time = time + 1

        if time <= 30 then
          return
        end

        Resources.play_audio(EXPLOSION_SFX)
        Field.shake(8, 6)

        create_explosions(bomb, hit_props)
        bomb:erase()
      end
    end

    if countdown:visible() then
      countdown_animator:set_state(tostring(state_n))
      countdown_animator:apply(countdown)
    end
  end

  bomb.on_collision_func = function()
    bomb:delete()
  end

  bomb.on_delete_func = function()
    Field.spawn(Explosion.new(), bomb:current_tile())
    bomb:erase()
  end

  Field.spawn(bomb, spawn_tile)

  return bomb
end

---@param hit_props HitProps
---@param spawn_tile Tile
function TimeBomb:spawn_dud(hit_props, spawn_tile)
  local bomb = Obstacle.new(Team.Other)
  bomb:set_health(self._health)
  bomb:set_height(self._height)
  bomb:set_hit_props(hit_props)

  bomb:add_aux_prop(AuxProp.new():declare_immunity(~Hit.Drag))

  bomb.can_move_to_func = function(tile)
    return tile:is_walkable() and not tile:is_reserved()
  end

  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
  defense_rule.defense_func = function(_, _, _, _)
    if not bomb:deleted() then
      Resources.play_audio(EXPLOSION_SFX)
      Field.shake(8, 6)

      create_explosions(bomb, hit_props)
    end

    bomb:erase()
  end
  bomb:add_defense_rule(defense_rule)

  local bomb_animation = bomb:animation()
  bomb_animation:load(ANIM_PATH)
  bomb_animation:set_state(self._state_prefix .. "DUD")
  bomb_animation:set_playback(Playback.Loop)

  local bomb_sprite = bomb:sprite()
  bomb_sprite:set_texture(TEXTURE)
  bomb_sprite:set_never_flip(true)

  if self._play_spawn_animation then
    bomb.on_spawn_func = function()
      Resources.play_audio(SPAWN_SFX)
    end

    bomb_animation:set_state(self._state_prefix .. "SPAWN")
    bomb_animation:on_complete(function()
      bomb_animation:set_state(self._state_prefix .. "DUD")
      bomb_animation:set_playback(Playback.Loop)

      bomb:enable_hitbox(true)
    end)
  end

  local time = 0
  bomb.on_update_func = function()
    bomb:attack_tile()

    time = time + 1

    if time > 60 then
      bomb:delete()
    end
  end

  bomb.on_collision_func = function()
    bomb:delete()
  end

  bomb.on_delete_func = function()
    Field.spawn(Explosion.new(), bomb:current_tile())
    bomb:erase()
  end

  Field.spawn(bomb, spawn_tile)

  return bomb
end

return TimeBombLib
