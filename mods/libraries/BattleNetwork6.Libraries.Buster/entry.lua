local bn_assets = require("BattleNetwork.Assets")

local PEW_SFX = bn_assets.load_audio("buster_pshot.ogg")
local FLARE_TEXTURE = bn_assets.load_texture("buster_flare.png")
local FLARE_ANIM_PATH = bn_assets.fetch_animation_path("buster_flare.animation")

local COOLDOWN_TABLE = {
  { 5, 9, 13, 17, 21, 25 },
  { 4, 8, 11, 15, 18, 21 },
  { 4, 7, 10, 13, 16, 18 },
  { 3, 5, 7,  9,  11, 13 },
  { 3, 4, 5,  6,  7,  8 }
}
local SHOOT_FRAME_DATA = { { 1, 1 }, { 2, 2 }, { 3, 2 }, { 1, 1 } }

---@class BattleNetwork6.Libraries.Buster
local BusterLib = {}

---@param user Entity
---@param rapid_level number
---@param create_spell fun(): Entity
local function create_action(user, rapid_level, create_spell)
  local action = Action.new(user, "CHARACTER_SHOOT")
  action:set_lockout(ActionLockout.new_sequence())
  action:create_step()

  -- override animation
  action:override_animation_frames(SHOOT_FRAME_DATA)

  rapid_level = math.max(math.min(rapid_level, #COOLDOWN_TABLE), 1)
  local cooldowns = COOLDOWN_TABLE[rapid_level]

  local cooldown = cooldowns[6]
  local elapsed_frames = 0
  local spell_erased_frame = 0

  local spell

  action.on_update_func = function()
    if spell_erased_frame == 0 and (spell and spell:will_erase_eof()) then
      spell_erased_frame = elapsed_frames
    end

    elapsed_frames = elapsed_frames + 1

    if spell_erased_frame > 0 and elapsed_frames - spell_erased_frame >= cooldown then
      action:end_action()
      return
    end

    if elapsed_frames > 5 then
      local motion_x = 0
      local motion_y = 0

      if user:input_has(Input.Held.Left) then
        motion_x = motion_x - 1
      end

      if user:input_has(Input.Held.Right) then
        motion_x = motion_x + 1
      end

      if user:input_has(Input.Held.Up) then
        motion_y = motion_y - 1
      end

      if user:input_has(Input.Held.Down) then
        motion_y = motion_y + 1
      end

      if user:team() == Team.Blue then
        motion_x = -motion_x
      end

      if (motion_x ~= 0 and user:can_move_to(user:get_tile(Direction.Right, motion_x))) or
          (motion_y ~= 0 and user:can_move_to(user:get_tile(Direction.Down, motion_y))) then
        action:end_action()
      end
    end
  end

  action:on_anim_frame(2, function()
    local initial_x = user:current_tile():x()

    spell = create_spell()

    spell:on_delete(function()
      local tiles_travelled = math.max(math.abs(initial_x - spell:current_tile():x()), 1)
      cooldown = cooldowns[tiles_travelled] or cooldown
    end)

    Field.spawn(spell, user:current_tile())
  end)

  return action
end

---@param user Entity
---@param charged boolean
---@param hit_props HitProps
function BusterLib.create_spell(user, charged, hit_props)
  local spell = Spell.new(user:team())
  spell:set_facing(user:facing())

  spell:set_hit_props(hit_props)

  local tiles_travelled = 1
  local move_timer = 0

  spell.on_spawn_func = function()
    Resources.play_audio(PEW_SFX)
  end

  spell.on_update_func = function()
    spell:attack_tile()

    move_timer = move_timer + 1

    if move_timer < 2 then
      return
    end

    local tile = spell:get_tile(spell:facing(), 1)

    if tile then
      tiles_travelled = tiles_travelled + 1
      spell:teleport(tile)
    else
      spell:delete()
    end

    move_timer = 0
  end

  spell.on_collision_func = function()
    spell:delete()
  end

  spell.on_attack_func = function(self, entity)
    local hit_x = 0
    local hit_y = entity:height()
    local state = "PEASHOT"

    if charged then
      hit_y = hit_y / 2
      state = "CHARGED_SHOT"
    else
      hit_x = entity:sprite():width() * (math.random(0, 1) - 0.5)
      hit_y = math.random() * hit_y
    end

    local movement_offset = entity:movement_offset()
    hit_x = hit_x + movement_offset.x
    hit_y = hit_y - movement_offset.y

    local hit_artifact = bn_assets.HitParticle.new(state)
    hit_artifact:set_offset(hit_x, -hit_y)
    hit_artifact:set_layer(-1)

    local hit_animation = hit_artifact:animation()
    hit_animation:set_state(state)
    hit_animation:on_complete(function()
      hit_artifact:erase()
    end)

    Field.spawn(hit_artifact, entity:current_tile())
  end

  spell.on_delete_func = function()
    spell:erase()
  end

  return spell
end

---@param user Entity
---@param rapid_level number
---@param create_spell fun(): Entity
function BusterLib.create_action(user, rapid_level, create_spell)
  local action = create_action(user, rapid_level, create_spell)

  -- set up buster attachment
  local buster_attachment = action:create_attachment("BUSTER")

  local buster_sprite = buster_attachment:sprite()
  buster_sprite:set_texture(user:texture())
  buster_sprite:set_palette(user:palette())
  buster_sprite:set_layer(-2)
  buster_sprite:use_root_shader()

  local buster_animation = buster_attachment:animation()
  buster_animation:copy_from(user:animation())
  buster_animation:set_state("BUSTER", SHOOT_FRAME_DATA)

  -- flare attachment
  action:on_anim_frame(3, function()
    local flare_attachment = buster_attachment:create_attachment("ENDPOINT")
    local flare_sprite = flare_attachment:sprite()
    flare_sprite:set_texture(FLARE_TEXTURE)
    flare_sprite:set_layer(-3)

    local animation = flare_attachment:animation()
    animation:load(FLARE_ANIM_PATH)
    animation:set_state("DEFAULT")

    animation:apply(flare_sprite)
  end)

  return action
end

---@param user Entity
---@param rapid_level number
---@param create_spell fun(): Entity
function BusterLib.create_unarmed_action(user, rapid_level, create_spell)
  return create_action(user, rapid_level, create_spell)
end

return BusterLib
