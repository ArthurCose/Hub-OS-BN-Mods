---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = Resources.load_texture("red_fruit.png")
local ANIM_PATH = "red_fruit.animation"

local APPEAR_SFX = bn_assets.load_audio("appear.ogg")

local EXPLOSION_TEXTURE = bn_assets.load_texture("small_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("small_explosion.animation")
local EXPLODE_SFX = bn_assets.load_audio("explosion_defeatedboss.ogg")

---@param entity Entity
local function reward(entity)
  local recover = bn_assets.Recovery.new(entity, 300)

  Field.spawn(recover, entity:current_tile())
end

local function pick_tile()
  local tiles = Field.find_tiles(function(tile)
    return tile:is_walkable() and not tile:is_reserved()
  end)

  if #tiles == 0 then
    return
  end

  return tiles[math.random(#tiles)]
end

---@param tile Tile
local function spawn_explosion(tile)
  local explosion = Artifact.new()
  explosion:set_texture(EXPLOSION_TEXTURE)
  explosion:set_never_flip()
  explosion:set_layer(-3)
  explosion:set_elevation(16)

  local animation = explosion:animation()
  animation:load(EXPLOSION_ANIM_PATH)
  animation:set_state("DEFAULT")

  animation:on_complete(function()
    explosion:delete()
  end)

  Resources.play_audio(EXPLODE_SFX)

  Field.spawn(explosion, tile)
end

---@param owner Entity
---@param spawn_tile Tile
local function spawn_apple(owner, spawn_tile)
  local apple = Obstacle.new(Team.Other)
  apple:set_owner(owner)
  apple:set_health(1)

  -- track attacker for rewards
  ---@type Entity?
  local attacker
  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
  defense_rule.defense_func = function(defense, spell_attacker, defender, hit_props)
    if defense:damage_blocked() or hit_props.damage <= 0 then
      return
    end

    local detected_attacker = Field.get_entity(hit_props.context.aggressor) or spell_attacker

    if Living.from(detected_attacker) then
      attacker = detected_attacker
    end
  end

  apple:add_defense_rule(defense_rule)

  -- animation
  apple:set_texture(TEXTURE)
  apple:set_never_flip(true)
  apple:set_height(20)

  local animation = apple:animation()
  animation:load(ANIM_PATH)
  animation:set_state("DEFAULT")

  local disappear = function()
    local poof = bn_assets.MobMove.new("MEDIUM_END")
    poof:set_elevation(apple:height() // 2)

    poof.on_spawn_func = function()
      apple:current_tile():remove_entity(apple)
    end

    Field.spawn(poof, apple:current_tile())
  end

  local appear = function()
    local tile = pick_tile()

    if not tile then
      return
    end

    local poof = bn_assets.MobMove.new("MEDIUM_END")
    poof:set_elevation(apple:height() // 2)

    tile:reserve_for(apple)

    poof.on_spawn_func = function()
      tile:remove_reservation_for(apple)
      poof:current_tile():add_entity(apple)
    end

    Field.spawn(poof, tile)
  end

  for i = 1, 6 do
    animation:on_frame(2 * i, disappear)
  end

  for i = 1, 5 do
    animation:on_frame(1 + 2 * i, appear)
  end

  animation:on_complete(function()
    apple:erase()
  end)

  apple.on_delete_func = function()
    spawn_explosion(apple:current_tile())
    apple:erase()

    if attacker then
      reward(attacker)
    end
  end

  Field.spawn(apple, spawn_tile)
end

---@param user Entity
function card_init(user, props)
  local action = Action.new(user)
  action:set_lockout(ActionLockout.new_async(20))

  action.on_execute_func = function()
    local spawn_tile = pick_tile()

    if not spawn_tile then
      return
    end

    Resources.play_audio(APPEAR_SFX)
    spawn_apple(user, spawn_tile)
  end

  return action
end
