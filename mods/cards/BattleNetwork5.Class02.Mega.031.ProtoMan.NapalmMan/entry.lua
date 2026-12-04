---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local NAVI_TEXTURE = Resources.load_texture("navi_napalmman.png")
local NAVI_ANIM_PATH = _folder_path .. "navi_napalmman.animation"

local BOMB_TEXTURE = bn_assets.load_texture("napalm_bomb.png")
local BOMB_ANIM_PATH = bn_assets.fetch_animation_path("napalm_bomb.animation")

local NAPALM_FIRE_TEXTURE = bn_assets.load_texture("napalm_fire.png")
local NAPALM_FIRE_ANIM_PATH = bn_assets.fetch_animation_path("napalm_fire.animation")

local LAUNCH_SFX = bn_assets.load_audio("canguard.ogg")
local EXPLOSION_SFX = bn_assets.load_audio("magnum_explode.ogg")

---@param user Entity
---@param tile Tile
---@param hit_props HitProps?
local function spawn_fire(user, tile, hit_props)
  local spell = Spell.new(user:team())
  spell:set_facing(user:facing())
  spell:set_texture(NAPALM_FIRE_TEXTURE)
  spell:set_layer(-2)

  local animation = spell:animation()
  animation:load(NAPALM_FIRE_ANIM_PATH)
  animation:set_state("DEFAULT")

  animation:on_complete(function()
    spell:delete()
  end)

  if hit_props then
    spell:set_hit_props(hit_props)
  end

  spell.on_spawn_func = function()
    if hit_props then
      spell:attack_tile()
    end
  end

  Field.spawn(spell, tile)
end

---@param user Entity
---@param hit_props HitProps
local function launch_napalm(user, hit_props)
  local spell = Spell.new(user:team())
  spell:set_facing(user:facing())
  spell:set_texture(BOMB_TEXTURE)
  spell:set_hit_props(hit_props)

  local animation = spell:animation()
  animation:load(BOMB_ANIM_PATH)
  animation:set_state("NAPALM")

  local AIR_TIME = 40
  local TARGET_DISTANCE = Tile:width() * 4
  local PEAK_HEIGHT = 160

  if user:facing() == Direction.Left then
    TARGET_DISTANCE = -TARGET_DISTANCE
  end

  local target_tile = user:get_tile(user:facing(), TARGET_DISTANCE / Tile:width())

  local time = 0
  local function update_position()
    local progress = time / AIR_TIME

    local x = progress * TARGET_DISTANCE
    local y_progress = (1 + 7 * progress) / 8
    local y = math.sin(math.pi * y_progress) * PEAK_HEIGHT

    spell:set_offset(x, 0)
    spell:set_elevation(y)
  end

  spell.on_spawn_func = update_position

  local hit_enemy = false

  spell.on_update_func = function()
    time = time + 1
    update_position()

    if target_tile and time == AIR_TIME - 1 then
      spell:attack_tile(target_tile)
    end

    if time < AIR_TIME then
      return
    end

    if not target_tile or not target_tile:is_walkable() then
      spell:delete()
      return
    end

    spell:erase()

    spawn_fire(user, target_tile)
    Resources.play_audio(EXPLOSION_SFX)

    if hit_enemy then
      return
    end

    local x, y = target_tile:x(), target_tile:y()
    local side_tiles = {}

    for y_offset = -1, 1 do
      for x_offset = -1, 1 do
        local tile = Field.tile_at(x + x_offset, y + y_offset)

        if tile and tile ~= target_tile and not tile:is_edge() then
          side_tiles[#side_tiles + 1] = tile
        end
      end
    end

    -- spawn half of the fire immediately
    for _ = 1, #side_tiles // 2 do
      local i = math.random(#side_tiles)
      local tile = table.remove(side_tiles, i)
      spawn_fire(user, tile, hit_props)
    end

    -- spawn the rest after some delay
    local delay = 3
    local artifact = Artifact.new()

    artifact.on_update_func = function()
      if delay > 0 then
        delay = delay - 1
        return
      end

      artifact:delete()

      for _, tile in ipairs(side_tiles) do
        spawn_fire(user, tile, hit_props)
      end
    end

    Field.spawn(artifact, 0, 0)
  end

  spell.on_collision_func = function()
    hit_enemy = true
  end

  spell.on_delete_func = function()
    local poof = bn_assets.MobMove.new("MEDIUM_END")
    local offset = spell:offset()
    poof:set_offset(offset.x, offset.y)
    poof:set_elevation(spell:elevation())

    poof.on_spawn_func = function()
      spell:erase()
    end

    Field.spawn(poof, spell:current_tile())
  end

  Field.spawn(spell, user:current_tile())
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
  return ChipNaviLib.create_action(user, function(action, navi)
    -- decorate navi
    navi:set_texture(NAVI_TEXTURE)

    local navi_animation = navi:animation()
    navi_animation:load(NAVI_ANIM_PATH)

    -- hole panel check
    if not navi:current_tile():is_walkable() then
      return
    end

    -- add steps

    local idle_step = action:create_step()
    local idle_delay = 30
    idle_step.on_update_func = function()
      idle_delay = idle_delay - 1

      if idle_delay <= 0 then
        idle_step:complete_step()
      end
    end

    local attack_step = action:create_step()
    attack_step.on_update_func = function()
      -- we want the on_update_func for this step to run once
      -- other callbacks will handle updating + ending the step
      attack_step.on_update_func = nil

      navi_animation:set_state("NAPALM_START")

      navi_animation:on_complete(function()
        navi_animation:set_state("NAPALM_LAUNCH")
        navi_animation:on_frame(1, function()
          Resources.play_audio(LAUNCH_SFX)

          local hit_props = HitProps.from_card(props, user:context())
          launch_napalm(user, hit_props)
        end)

        navi_animation:on_complete(function()
          attack_step:complete_step()
        end)
      end)
    end

    -- delay before disappearing
    local end_delay_step = action:create_step()
    local end_timer = 80
    end_delay_step.on_update_func = function()
      end_timer = end_timer - 1

      if end_timer <= 0 then
        end_delay_step:complete_step()
      end
    end
  end)
end
