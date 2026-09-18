-- BeastClaw for Base Falzar.
local bn_assets       = require("BattleNetwork.Assets")
local PanelStepLib    = require("dev.konstinople.library.panel_step")
local SwordLib        = require("dev.konstinople.library.sword")

local SLASH_TEXTURE   = Resources.load_texture("claw.png")
--local COL_TEXTURE     = bn_assets.load_texture("colonel_slashes.png")
local SLASH_ANIM_PATH = "claw.animation"
--local COL_ANIM        = bn_assets.fetch_animation_path("colonel_slashes.animation")
local AUDIO           = bn_assets.load_audio("sword.ogg") -- temporary

local sword           = SwordLib.new_sword()
sword:use_hand()
sword:set_frame_data({ { 1, 2 }, { 2, 2 }, { 3, 2 }, { 4, 1 }, { 4, 1 } })

local panel_step = PanelStepLib.new_panel_step()
panel_step:set_return_frame(20)
panel_step:set_dest_func(function(user)
  -- Temp implementation
  local tile

  local enemy_filter = function(character)
    return character:team() ~= user:team() and character:hittable()
  end

  local enemy_list = Field.find_nearest_characters(user, enemy_filter)
  if #enemy_list > 0 then
    tile = enemy_list[1]:current_tile()
  else
    tile = user:get_tile(user:facing(), 3)
  end
  tile = tile:get_tile(user:facing_away(), 1)

  if not tile then return nil end
  return tile
end)

local function create_spell(spells, user, props, x_offset, y_offset)
  local h_tile = user:get_tile(user:facing(), x_offset)
  if not h_tile then return end

  local tile = h_tile:get_tile(Direction.Down, y_offset)
  if not tile then return end

  local spell = Spell.new(user:team())
  spell:set_facing(user:facing())
  spell:set_hit_props(props)

  spell.on_update_func = function(self)
    self:current_tile():attack_entities(self)
  end

  Field.spawn(spell, tile)
  spells[#spells + 1] = spell
end

local function spawn_artifact(spells, user, state)
  local tile = user:get_tile(user:facing(), 1)
  if not tile then return end

  local fx = Spell.new()
  fx:set_facing(user:facing())
  fx:set_texture(SLASH_TEXTURE)
  local anim = fx:animation()
  anim:load(SLASH_ANIM_PATH)
  anim:set_state(state)

  anim:on_complete(function()
    fx:erase()
    for _, spell in ipairs(spells) do
      spell:delete()
    end
  end)

  Field.spawn(fx, tile)
end

return function(user, props)
  local function create_wide()
    local spells = {}
    spawn_artifact(spells, user, "WIDE")
    create_spell(spells, user, props, 1, 1)
    create_spell(spells, user, props, 1, 0)
    create_spell(spells, user, props, 1, -1)
    Resources.play_audio(AUDIO)
  end

  local function create_long()
    local spells = {}
    spawn_artifact(spells, user, "LONG")
    create_spell(spells, user, props, 1, 0)
    create_spell(spells, user, props, 2, 0)
    Resources.play_audio(AUDIO)
  end

  local function create_norm() -- Unused atm
    local spells = {}
    spawn_artifact(spells, user, "DEFAULT")
    create_spell(spells, user, props, 1, 0)
    Resources.play_audio(AUDIO)
  end

  return panel_step:create_action(user, function(action)
    -- BeastClaw hits twice: Long, then Wide
    sword:create_action_step(action, function() create_long() end)
    sword:create_action_step(action, function() create_wide() end)
  end)
end
