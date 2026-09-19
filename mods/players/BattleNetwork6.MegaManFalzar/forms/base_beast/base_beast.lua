---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type dev.konstinople.library.ai
local Ai = require("dev.konstinople.library.ai")
local IteratorLib = Ai.IteratorLib
local beast_claw = require("beast_claw.lua")

local BEASTOUT_ICON = Resources.load_texture("beastout_icon.png")
local BEASTOUT_BUTTON_PREVIEW = Resources.load_texture("beastout_preview.png")
local BEASTOUT_BUTTON_TEXTURE = Resources.load_texture("beastout_button.png")
local BEASTOUT_BUTTON_ANIMATION = "beastout_button.animation"

local BUTTON_SFX = bn_assets.load_audio("falzar_mid.ogg")
local INTRO_SFX = bn_assets.load_audio("falzar_high.ogg")
local FEATHER_SFX = bn_assets.load_audio("feather.ogg")

local BaseBeast = {}

local BUSTER_FRAMES = { { 1, 1 }, { 2, 2 }, { 3, 2 }, { 4, 3 } }
local DIRECTION_INPUTS = {
  { Input.Held.Left,  Direction.Left },
  { Input.Held.Right, Direction.Right },
  { Input.Held.Up,    Direction.Up },
  { Input.Held.Down,  Direction.Down },
}

---@param player Entity
local function movement_check(player)
  for _, tuple in ipairs(DIRECTION_INPUTS) do
    if not player:input_has(tuple[1]) then
      goto continue
    end

    local tile = player:get_tile(tuple[2], 1)

    if player:can_move_to(tile) then
      return true
    end

    ::continue::
  end

  return false
end

---@param player Entity
---@param hit_props HitProps
---@param max_dist number
---@param tile Tile
local function spawn_feather(player, hit_props, max_dist, tile)
  local feather = Spell.new(player:team())
  feather:set_facing(player:facing())
  feather:set_hit_props(hit_props)
  feather:set_texture(player:texture())
  feather:set_elevation(24)

  local feather_anim = feather:animation()
  feather_anim:copy_from(player:animation())
  feather_anim:set_state("FEATHER")

  feather.on_update_func = function()
    feather:attack_tile()

    if feather:is_moving() then
      return
    end

    if max_dist <= 0 then
      feather:delete()
      return
    end

    max_dist = max_dist - 1

    local next_tile = feather:get_tile(feather:facing(), 1)

    if not next_tile then
      feather:delete()
    end

    feather:slide(next_tile, 3)
  end

  feather.on_attack_func = function()
    local particle = bn_assets.HitParticle.new("CHARGED_SHOT")

    local movement_offset = feather:movement_offset()
    particle:set_offset(
      movement_offset.x + math.random(-8, 8),
      movement_offset.y + math.random(-8, 8) - feather:elevation()
    )

    Field.spawn(particle, feather:current_tile())

    feather:erase()
  end

  feather.on_delete_func = function()
    local particle = bn_assets.HitParticle.new("PEASHOT")
    particle:set_elevation(feather:elevation())
    Field.spawn(particle, feather:current_tile())

    feather:erase()
  end

  Field.spawn(feather, tile)
end

---@param player Entity
local function create_buster_action(player)
  local action = Action.new(player)
  action:set_lockout(ActionLockout.new_sequence())

  local step = action:create_step()

  action.on_execute_func = function()
    -- buster attachment
    local buster = action:create_attachment("BUSTER")
    buster:sprite():set_texture(player:texture())

    local buster_anim = buster:animation()
    buster_anim:copy_from(player:animation())
    buster_anim:set_state("BUSTER", BUSTER_FRAMES)
    buster_anim:set_playback(Playback.Loop)

    -- feather hit props
    local hit_props = HitProps.new(
      player:attack_level(),
      Hit.None,
      Element.None,
      player:context()
    )

    -- animation
    local animation = player:animation()
    animation:set_state("CHARACTER_SHOOT", BUSTER_FRAMES)
    animation:set_playback(Playback.Loop)

    local completed = false

    ---@type Tile[]
    local side_tiles = {}
    local odd = false
    animation:on_frame(1, function()
      if completed then
        return
      end

      local tile_ahead = player:get_tile(player:facing(), 1)

      if tile_ahead then
        spawn_feather(player, hit_props, math.huge, tile_ahead)
      end

      odd = not odd

      if odd then
        return
      end

      side_tiles[1] = player:get_tile(Direction.Up, 1)
      side_tiles[2] = player:get_tile(Direction.Down, 1)

      for i = 1, #side_tiles do
        local tile = side_tiles[i]

        if not tile:is_edge() then
          spawn_feather(player, hit_props, 2, tile)
        end
      end
    end)

    animation:on_frame(2, function()
      Resources.play_audio(FEATHER_SFX)
    end)

    animation:on_complete(function()
      if not player:input_has(Input.Held.Shoot) or movement_check(player) then
        step:complete_step()
        completed = true
        return
      end
    end)
  end

  return action
end

---@param player Entity
function BaseBeast.override(player)
  local base_height = player:height()
  local base_charge_position = player:charge_position()

  -- adapt to new visuals
  player:set_height(55)
  player:set_charge_position(0, -30)

  -- air + float
  player:boost_augment("HubOS.Augments.IgnoreHoles", 1)
  player:boost_augment("HubOS.Augments.IgnoreNegativeTileEffects", 1)

  -- boosts
  local null_plus_30 = AuxProp.new()
      :require_card_primary_element(Element.None)
      :require_card_time_freeze(false)
      :increase_card_damage(30)

  player:add_aux_prop(null_plus_30)

  -- buster
  player:set_charge_with_shoot(false)


  local buster_component = player:create_component(Lifetime.Local)
  local previously_acting = false
  buster_component.on_update_func = function()
    -- prioritize new movements
    local should_test_movement = previously_acting
    previously_acting = player:has_actions()

    if should_test_movement and movement_check(player) then
      return
    end

    if player:input_has(Input.Held.Shoot) and not player:has_actions() and not player:is_inactionable() then
      player:start_context(ActionType.Normal)
      player:queue_action(create_buster_action(player))
    end
  end

  -- chip charge
  player.calculate_card_charge_time_func = function(self, card_properties)
    if not card_properties.time_freeze and card_properties.element == Element.None then
      return 40 -- only charge nondim null chips for FalzarClaw
    end
  end

  player.charged_card_func = function(self, card_properties)
    card_properties.damage = (player:attack_level() * 10) + 50
    return beast_claw(player, card_properties)
  end

  -- cleanup
  return function()
    player:set_height(base_height)
    player:set_charge_position(base_charge_position.x, base_charge_position.y)

    player:boost_augment("HubOS.Augments.IgnoreHoles", -1)
    player:boost_augment("HubOS.Augments.IgnoreNegativeTileEffects", -1)

    player:set_charge_with_shoot(true)

    player.calculate_card_charge_time_func = nil
    player.charged_card_func = nil

    buster_component:eject()

    player:cancel_actions()
    player:cancel_movement()
  end
end

---@param player Entity
local function create_random_movement_factory(player)
  return function()
    local tile = Ai.pick_same_team_tile(player)

    if not tile then
      return
    end

    tile:reserve_for(player)

    local action = Action.new(player)
    action:set_lockout(ActionLockout.new_sequence())

    local move_step = action:create_step()
    move_step.on_update_func = function()
      if not player:is_moving() then
        move_step:complete_step()
      end
    end

    action.on_execute_func = function()
      player:queue_default_player_movement(tile)
    end

    action.on_action_end_func = function()
      tile:remove_reservation_for(player)
    end

    return action
  end
end

---@param player Entity
local function beast_over(player)
  -- become invulnerable
  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.Always)
  defense_rule.defense_func = function(defense)
    defense:block_damage()
  end
  player:add_defense_rule(defense_rule)

  -- build AI
  local ai = Ai.new_ai(player)

  local random_movement_factory = create_random_movement_factory(player)

  local plan = ai:create_plan()
  plan:set_action_iter_factory(function()
    return IteratorLib.chain(
      random_movement_factory
    )
  end)

  return function()
    ai:eject()
    player:remove_defense_rule(defense_rule)
  end
end

---@param player Entity
---@param base_form PlayerForm
---@param beast_over_form PlayerForm
function BaseBeast.implement_forms(player, base_form, beast_over_form)
  -- require here to fix the circular dependency
  local Shared = require("../shared")

  ---@type _BattleNetwork6.MegaManFalzar.SharedState
  local shared_state = Shared.get_state(player)

  -- BeastOut Button
  local beastout_button = player:create_special_button()
  beastout_button:set_texture(BEASTOUT_BUTTON_TEXTURE)
  beastout_button:set_preview_texture(BEASTOUT_BUTTON_PREVIEW)
  beastout_button:set_description("Falzar. \
MegaMan's Beast form. \
\
Buster becomes FeatherShoot, a RapidBuster which \
spreads feathers that each deal BusterAttack damage. \
Non-dimming Null chips gain +30 ATK, and can be charged. \
The charge deals \
(BusterAttack * 10)+50 and hits twice.\
The charge changes depending on which Cross MegaMan is adopting.\
MegaMan also jumps to the nearest foe with any non-dimming chips.\
Finally, MegaMan gains AirShoes and FloatShoes. \
This form has no elemental weakness, but lasts 3 turns.")

  local button_anim = beastout_button:animation()
  button_anim:load(BEASTOUT_BUTTON_ANIMATION)

  local pressable = shared_state.beastouts_remaining > 0
  local staged = false

  if pressable then
    button_anim:set_state("UNSELECTED")
  else
    button_anim:set_state("SELECTED")
  end

  beastout_button.on_selection_change_func = function()
    if staged or shared_state.beastout_active or shared_state.beastouts_remaining <= 0 then
      return
    end

    -- Make sure there's an open slot for a form
    local staged_items = player:staged_items()
    local slots_used = 0

    for i = 1, #staged_items do
      local c = staged_items[i].category

      if c == "form" then
        slots_used = 5
        break
      elseif c ~= "deck_discard" then
        slots_used = slots_used + 1
      end
    end

    pressable = slots_used < 5 and not player:get_augment("BattleNetwork.Evil")

    if pressable then
      button_anim:set_state("UNSELECTED")
    else
      button_anim:set_state("SELECTED")
    end
  end

  beastout_button.use_func = function()
    if not pressable then
      return false
    end

    pressable = false
    staged = true
    button_anim:set_state("SELECTED")

    if player:is_local() then
      Resources.play_audio(BUTTON_SFX)
    end

    local form = base_form

    if shared_state.emotion_override == "TIRED" then
      form = beast_over_form
    end

    player:stage_form(form, BEASTOUT_ICON, function()
      pressable = true
      staged = false
      button_anim:set_state("UNSELECTED")
    end)

    return true
  end

  Shared.implement_form(player, base_form, {
    is_beast = true,
    folder_path = _folder_path,
    intro_sfx = INTRO_SFX,
    element = Element.None,
    charge_timing = { 0 },
    activate_callback = function()
      staged = false
    end
  })

  ---@type fun()?
  local beast_over_cleanup

  Shared.implement_form(player, beast_over_form, {
    is_beast = true,
    folder_path = _folder_path,
    intro_sfx = INTRO_SFX,
    element = Element.None,
    charge_timing = { 0 },
    activate_callback = function()
      beast_over_cleanup = beast_over(player)
      staged = false
    end,
    deactivate_callback = function()
      if beast_over_cleanup then
        beast_over_cleanup()
        beast_over_cleanup = nil
      end
    end
  })
end

return BaseBeast
