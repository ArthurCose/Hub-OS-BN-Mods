local bn_assets = require("BattleNetwork.Assets")
local INTRO_SFX = bn_assets.load_audio("form_intro.ogg")
local BEAST_OUT_TEXTURE = bn_assets.load_texture("beast_out_intro.png")
local BEAST_OUT_ANIM_PATH = bn_assets.fetch_animation_path("beast_out_intro.animation")

local MAX_TIME = 20
local GLOW = Color.new(100, 100, 100)

---@class BattleNetwork.FormIntro
local Lib = {}

---An artifact that can update and animate during the form intro
---@class BattleNetwork.FormIntro.FormArtifact
Lib.FormArtifact = {}
Lib.FormArtifact.new = function()
  local artifact = Artifact.new()
  local update_func

  local anim = artifact:animation()
  local sprite = artifact:sprite()
  artifact:create_component(Lifetime.Scene).on_update_func = function()
    anim:update()
    anim:apply(sprite)

    if update_func then
      update_func()
    end
  end

  local original_metatable = getmetatable(artifact)
  local metatable = {
    __index = function(t, k, v)
      return original_metatable.__index(t, k, v)
    end,
    __newindex = function(t, k, v)
      if k == "on_update_func" then
        update_func = v
      else
        original_metatable.__newindex(t, k, v)
      end
    end
  }
  setmetatable(artifact, metatable)

  return artifact
end


---@param player Entity
---@param form_texture_path string
---@param form_animation_path string
---@param form_state string?
function Lib.spawn_spinning_form(player, form_texture_path, form_animation_path, form_state)
  local artifact = Lib.FormArtifact.new()
  artifact:set_facing(player:facing())
  artifact:set_texture(form_texture_path)
  artifact:set_layer(-10)

  local anim = artifact:animation()
  anim:load(form_animation_path)
  anim:set_state(form_state or "CHARACTER_IDLE", { { 1, 1 } })

  local x_multiplier = 1

  if player:facing() == Direction.Left then
    x_multiplier = -1
  end

  local SLIDE_PX_PER_FRAME = 90 / MAX_TIME
  local ANGLE_PER_FRAME = math.pi * 2 * .8

  local time = 0
  artifact.on_update_func = function()
    artifact:set_color(GLOW)

    if time > MAX_TIME then
      artifact:delete()
    end

    local progress = time / MAX_TIME
    local angle = ANGLE_PER_FRAME * time
    local dist = SLIDE_PX_PER_FRAME * MAX_TIME * (1 - progress)

    artifact:set_offset(
      math.cos(angle) * dist * x_multiplier,
      math.sin(angle) * dist
    )

    time = time + 1
  end

  Field.spawn(artifact, player:current_tile())

  Resources.play_audio(INTRO_SFX, AudioBehavior.NoOverlap)
end

---@param player Entity
---@param form_texture_path string
---@param form_animation_path string
---@param form_state string?
function Lib.spawn_vibrating_form(player, form_texture_path, form_animation_path, form_state)
  local artifact = Lib.FormArtifact.new()
  artifact:set_facing(player:facing())
  artifact:set_texture(form_texture_path)
  artifact:set_layer(-10)

  local anim = artifact:animation()
  anim:load(form_animation_path)
  anim:set_state(form_state or "CHARACTER_IDLE", { { 1, 1 } })

  local x_multiplier = -1

  if player:facing() == Direction.Left then
    x_multiplier = 1
  end

  local SLIDE_PX_PER_FRAME = 30 / MAX_TIME

  local time = 0
  artifact.on_update_func = function()
    artifact:set_color(GLOW)

    if time > MAX_TIME then
      artifact:delete()
    end

    local progress = (time // 2 * 2) / MAX_TIME
    local dist = SLIDE_PX_PER_FRAME * MAX_TIME * (1 - progress)

    if time % 2 == 0 then
      x_multiplier = -x_multiplier
    end

    artifact:set_offset(dist * x_multiplier, 0)

    time = time + 1
  end

  Field.spawn(artifact, player:current_tile())

  Resources.play_audio(INTRO_SFX, AudioBehavior.NoOverlap)
end

function Lib.animate_beast_out(player)
  local artifact = Lib.FormArtifact.new()
  artifact:set_texture(BEAST_OUT_TEXTURE)

  local anim = artifact:animation()
  anim:load(BEAST_OUT_ANIM_PATH)
  anim:set_state("DEFAULT")
  anim:set_playback(Playback.Loop)

  local visible = player:sprite():visible()

  if visible then
    artifact.on_spawn_func = function()
      player:hide()
    end

    artifact:on_delete(function()
      player:reveal()
    end)
  end

  local time = 0
  artifact.on_update_func = function()
    time = time + 1

    Field.shake(5, 5)

    if time > MAX_TIME + 50 then
      artifact:delete()
    end
  end

  Field.spawn(artifact, player:current_tile())
end

return Lib
