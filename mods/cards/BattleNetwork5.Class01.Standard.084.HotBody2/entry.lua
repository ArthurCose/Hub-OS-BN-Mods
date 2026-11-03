---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local FIRE_TEXTURE = bn_assets.load_texture("fire_circle.png")
local FIRE_ANIM_PATH = bn_assets.fetch_animation_path("fire_circle.animation")

local FIRE_SFX = bn_assets.load_audio("dragon1.ogg")

---@param team Team
---@param tile Tile
local function tile_contains_enemies(team, tile)
  local contains_enemies = false

  tile:find_entities(function(entity)
    if not entity:hittable() then
      return false
    end

    if entity:team() ~= team or entity:team() == Team.Other then
      contains_enemies = true
    end

    return false
  end)

  return contains_enemies
end

local spawn_fire

---@param start_tile Tile
---@param team Team
---@param facing Direction
---@param hit_props HitProps
---@param spread_map table<Tile, boolean>
---@param spread_callback? fun()
local function try_spread(start_tile, team, facing, hit_props, spread_map, spread_callback)
  local spread = false
  local start_x, start_y = start_tile:x(), start_tile:y()

  for y = -1, 1 do
    for x = -1, 1 do
      local tile = Field.tile_at(start_x + x, start_y + y)

      if not tile or spread_map[tile] or not tile_contains_enemies(team, tile) then
        goto continue
      end

      spread_map[tile] = true
      spawn_fire(team, facing, hit_props, tile, spread_map, spread_callback)
      spread = true

      ::continue::
    end
  end

  return spread
end

---@param team Team
---@param facing Direction
---@param hit_props HitProps
---@param tile Tile
---@param spread_map table<Tile, boolean>
---@param spread_callback? fun()
spawn_fire = function(team, facing, hit_props, tile, spread_map, spread_callback)
  local spell = Spell.new(team)
  spell:set_facing(facing)
  spell:set_hit_props(hit_props)

  spell:set_texture(FIRE_TEXTURE)

  local animation = spell:animation()
  animation:load(FIRE_ANIM_PATH)
  animation:set_state("SPAWN")
  animation:on_frame(3, function()
    animation:set_state("LOOP")
    animation:set_playback(Playback.Loop)

    local completed = 0

    animation:on_complete(function()
      completed = completed + 1

      if completed == 2 and spread_callback then
        animation:on_frame(3, function()
          if try_spread(tile, team, facing, hit_props, spread_map) then
            spread_callback()
          end
        end)
      elseif completed >= 3 then
        animation:set_state("DESPAWN")
        animation:on_complete(function()
          spell:delete()
        end)
      end
    end)
  end)

  spell.on_update_func = function()
    spell:attack_tile()
  end

  Resources.play_audio(FIRE_SFX)

  Field.spawn(spell, tile)
end

---@param user Entity
function card_init(user, props)
  local action = Action.new(user, "CHARACTER_IDLE")
  action:set_lockout(ActionLockout.new_sequence())

  local wait_step = action:create_step()
  local remaining_time = 6
  wait_step.on_update_func = function()
    if remaining_time > 0 then
      remaining_time = remaining_time - 1
      return
    end

    wait_step:complete_step()
  end

  action.on_execute_func = function()
    local user_tile = user:current_tile()
    local team = user:team()
    local facing = user:facing()
    local hit_props = HitProps.from_card(props, user:context())

    local spread_map = { [user_tile] = true }
    local spread_again = false
    local spread_callback = function()
      if not spread_again then
        remaining_time = remaining_time + 40
        spread_again = true
      end
    end

    if try_spread(user_tile, team, facing, hit_props, spread_map, spread_callback) then
      -- if we've spread once, set the remaining time to 40
      remaining_time = 40
    end

    spawn_fire(team, facing, hit_props, user_tile, spread_map)
  end

  return action
end
