-- BN6 MegaMan - Falzar

---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type dev.konstinople.library.panel_step
local PanelStepLib = require("dev.konstinople.library.panel_step")
---@type dev.konstinople.library.chip_jump
local JumpLib = require("dev.konstinople.library.chip_jump")
local Shared = require("./forms/shared")

local implement_spout_form = require("forms/spout/spout.lua")
local implement_thawk_form = require("forms/thawk/thawk.lua")
local implement_tengu_form = require("forms/tengu/tengu.lua")
local implement_grnd_form = require("forms/grnd/grnd.lua")
local implement_dust_form = require("forms/dust/dust.lua")

local BaseBeast = require("forms/base_beast/base_beast.lua")
local implement_spout_beast = require("forms/spout_beast/spout_beast.lua")
local implement_thawk_beast = require("forms/thawk_beast/thawk_beast.lua")
local implement_tengu_beast = require("forms/tengu_beast/tengu_beast.lua")
local implement_grnd_beast = require("forms/grnd_beast/grnd_beast.lua")
local implement_dust_beast = require("forms/dust_beast/dust_beast.lua")

local BASE_TEXTURE = Resources.load_texture("battle.png")
local BASE_ANIMATION_PATH = _folder_path .. "battle.animation"
local BASE_EMOTIONS_TEXTURE = Resources.load_texture("emotions.png")
local BASE_EMOTIONS_ANIMATION = _folder_path .. "emotions.animation"

local BEASTOUT_NUMBER_TEXTURE = Resources.load_texture("beast_numbers.png")
local BEASTOUT_NUMBER_ANIMATION = _folder_path .. "beast_numbers.animation"

local LOCK_ON_TEXTURE = Resources.load_texture("lockon.png")
local LOCK_ON_ANIM_PATH = _folder_path .. "lockon.animation"
local LOCK_ON_ANIMATION = Animation.new(LOCK_ON_ANIM_PATH) -- declared here to avoid garbage data

local COUNT_ANIM = Animation.new(BEASTOUT_NUMBER_ANIMATION)

---@param player Entity
function player_init(player)
  player:set_height(38.0)
  player:load_animation(BASE_ANIMATION_PATH)
  player:set_texture(BASE_TEXTURE)

  player.normal_attack_func = function(self)
    return Buster.new(self, false, player:attack_level())
  end

  player.charged_attack_func = function(self)
    return Buster.new(self, true, player:attack_level() * 10)
  end

  -- Emotions
  EmotionsLib.implement_supported_full(player)

  -- Init + Grab shared state
  local shared_state = Shared.build_state(player, BASE_ANIMATION_PATH)

  -- Crosses
  local spout_form = player:create_form()
  implement_spout_form(player, spout_form)
  local thawk_form = player:create_form()
  implement_thawk_form(player, thawk_form)
  local tengu_form = player:create_form()
  implement_tengu_form(player, tengu_form)
  local grnd_form = player:create_form()
  implement_grnd_form(player, grnd_form)
  local dust_form = player:create_form()
  implement_dust_form(player, dust_form)


  -- Initializing BeastOut Forms. Require the so-called Fursuit to use
  local base_beast = player:create_hidden_form()  -- IMPLEMENTED
  local beast_over = player:create_hidden_form()  -- IMPLEMENTED
  local spout_beast = player:create_hidden_form() -- MISSING CHIP CHARGE
  local thawk_beast = player:create_hidden_form() -- MISSING CHIP CHARGE
  local tengu_beast = player:create_hidden_form() -- MISSING CHIP CHARGE
  local grnd_beast = player:create_hidden_form()  -- MISSING CHIP CHARGE
  local dust_beast = player:create_hidden_form()  -- MISSING CHIP CHARGE

  -- Preparing BeastOut EmotionWindow
  local window_count = player:emotion_node():create_node()
  window_count:set_offset(31, 0) -- Could probably do this from the .animation file

  -- intializing beast out variables on spawn
  local fursuit -- Will check for Augments on Turn 1
  local beast_limit = 0

  local beast_turns = player:recall("BEASTOUT_COUNTER")
  local beast_used_last_battle = player:recall("BEASTOUT_USED") ~= nil
  local is_pvp = false

  player.on_spawn_func = function()
    -- handle carried over TIRED + EXHAUSTED emotions
    if player:emotion() == "TIRED" or player:emotion() == "EXHAUSTED" then
      player:set_emotion("DEFAULT")
    end

    -- each part of the fursuit grants an extra BeastOut turn
    if player:get_augment("BattleNetwork6.BeastHelm") then beast_limit = beast_limit + 1 end
    if player:get_augment("BattleNetwork6.BeastLegs") then beast_limit = beast_limit + 1 end
    if player:get_augment("BattleNetwork6.BeastBody") then beast_limit = beast_limit + 1 end
    if player:get_augment("BattleNetwork6.BeastArms") then beast_limit = beast_limit + 1 end

    fursuit = beast_limit > 0

    if beast_limit > 3 then -- with all the drives, BeastOver becomes available
      shared_state.beastouts_remaining = 2
      beast_limit = 3
    end

    -- detect PvP
    local oppponent_find_func = function(entity)
      return not player:is_team(entity)
    end

    is_pvp = #Field.find_players(oppponent_find_func) > 0

    if is_pvp then
      -- Allow full beast turns in PVP
      beast_turns = beast_limit
    else
      beast_turns = beast_turns or beast_limit

      -- If we are not in PvP and we didn't use beast out in our last battle,
      -- the turn counter increases by 1 at the start of each PvE battle
      if not beast_used_last_battle then
        beast_turns = math.min(beast_turns + 1, beast_limit)
        player:remember("BEASTOUT_COUNTER", beast_turns)
      end


      player:forget("BEASTOUT_USED")
    end

    --local soul_turn = player:get_augment("BattleNetwork5.NaviCustomizer.Program35.SoulTime1")
    --if soul_turn then beast_limit = 3 + soul_turn:level() end

    if not fursuit then -- may be the most insane check i've ever written
      return
    end

    if beast_turns == 0 then
      shared_state.emotion_override = "TIRED"
      -- prevent two uses of beast over
      shared_state.beastouts_remaining = math.min(shared_state.beastouts_remaining, 1)
    else
      -- allow at least one beast out
      shared_state.beastouts_remaining = math.max(shared_state.beastouts_remaining, 1)
    end

    window_count:set_texture(BEASTOUT_NUMBER_TEXTURE) -- display beastout turn counter

    BaseBeast.implement_forms(player, base_beast, beast_over)
    implement_spout_beast(player, spout_beast)
    implement_thawk_beast(player, thawk_beast)
    implement_tengu_beast(player, tengu_beast)
    implement_grnd_beast(player, grnd_beast)
    implement_dust_beast(player, dust_beast)
    shared_state.base_beast_form = base_beast
    shared_state.beast_over_form = beast_over

    Shared.build_beast_out_map(player, {
      { spout_form, spout_beast },
      { thawk_form, thawk_beast },
      { tengu_form, tengu_beast },
      { grnd_form,  grnd_beast },
      { dust_form,  dust_beast },
    })

    COUNT_ANIM:set_state(tostring(beast_turns))
    COUNT_ANIM:apply(window_count)
  end

  -- BeastOut Turn Tracker component
  -- Will also implement Lock-On, BeastOut Forms and EmotionWindow if Fursuit is present
  local lock_on_component = player:create_component(Lifetime.ActiveBattle)
  local turn_tracker = player:create_component(Lifetime.CardSelectOpen)
  turn_tracker.on_update_func = function()
    if not fursuit then
      -- minor optimization? in case player doesn't have fursuit
      turn_tracker:eject()
      lock_on_component:eject()
      return
    end

    if not shared_state.beastout_active then
      return
    end

    if beast_turns > 0 then
      -- count down
      beast_turns = beast_turns - 1
      COUNT_ANIM:set_state(tostring(beast_turns))
      COUNT_ANIM:apply(window_count)

      if not is_pvp then
        player:remember("BEASTOUT_COUNTER", beast_turns --[[@as number]])
      end

      return
    end

    -- deactivate beast out
    if shared_state.active_form then
      shared_state.active_form:deactivate()
      shared_state.active_form = nil
    else
      -- if the deactivate doesn't work
      player:set_texture(BASE_TEXTURE)
      player:load_animation(BASE_ANIMATION_PATH)
      player:set_emotions_texture(BASE_EMOTIONS_TEXTURE)
      player:load_emotions_animation(BASE_EMOTIONS_ANIMATION)
    end

    Shared.cancel_beast_out(player)
  end

  -- Function to replace staged forms when relevant (i.e., when BeastOut is active)
  -- May be temporary, might be a cleaner way to go about this
  local form_replacer = function()
    local staging_beast = true

    if shared_state.active_form and shared_state.selected_form == shared_state.base_beast_form then
      -- if Cross active and player stages Beast
      -- convert form to beast variant, unless we're entering beast over
      if shared_state.emotion_override ~= "TIRED" then
        local beast_form = shared_state.beast_out_map[shared_state.active_form]
        player:stage_form(beast_form)
      end
    elseif shared_state.beastout_active and shared_state.selected_form then
      -- if BeastOut active and player stages a Cross
      local beast_form = shared_state.beast_out_map[shared_state.selected_form]
      shared_state.selected_form:deactivate()
      player:stage_form(beast_form)
    else
      staging_beast = shared_state.selected_form == shared_state.beast_over_form
    end

    if staging_beast then
      -- decrement immediately
      beast_turns = math.max(beast_turns - 1, 0)

      COUNT_ANIM:set_state(tostring(beast_turns))
      COUNT_ANIM:apply(window_count)

      -- remember beast out being used for the next battle
      player:remember("BEASTOUT_USED", 1)
      player:remember("BEASTOUT_COUNTER", beast_turns)
    end
  end

  -- Component to track active forms and call the replacement function if necessary
  local form_tracker = player:create_component(Lifetime.CardSelectClose)
  form_tracker.on_update_func = function()
    local top_item = player:staged_item(1)

    if top_item and top_item.category == "form" then
      form_replacer()
    end
  end


  -- BeastOut Lock-On
  local beast_attack_tile
  local target

  local locked_on = false
  local lock_on_sprite = nil
  local lock_on_time = 0
  LOCK_ON_ANIMATION:set_state("IDLE")
  LOCK_ON_ANIMATION:set_playback(Playback.Bounce)

  local panel_step = PanelStepLib.new_panel_step()
  panel_step:set_dest_func(function() return beast_attack_tile end)

  local lockon_cleanup = function()
    locked_on = false

    if target and not target:deleted() then
      target:sprite():remove_node(lock_on_sprite)
    end

    lock_on_sprite = nil
    target = nil
  end

  local function find_next_target()
    -- build a filter for enemies ahead
    local facing_multiplier = 1

    if player:facing() == Direction.Left then
      facing_multiplier = -1
    end

    local player_tile = player:current_tile()

    local base_enemy_filter = function(character)
      if character:is_team(player) or not character:hittable() then
        return
      end

      local distance =
          (character:current_tile():x() - player_tile:x()) * facing_multiplier

      return distance > 0
    end

    -- prioritize enemies dead ahead
    local dead_ahead_enemy_filter = function(character)
      return base_enemy_filter(character) and character:current_tile():y() == player_tile:y()
    end

    local enemy_list = Field.find_nearest_characters(player, dead_ahead_enemy_filter)

    if #enemy_list > 0 then
      return enemy_list[1]
    end

    -- try finding any enemy ahead
    enemy_list = Field.find_nearest_characters(player, base_enemy_filter)

    return enemy_list[1]
  end

  lock_on_component.on_update_func = function()
    if not shared_state.beastout_active then
      lockon_cleanup()
      return
    end

    if player:has_actions() then
      return
    end

    -- update target
    local next_target = find_next_target()
    locked_on = next_target ~= nil

    if next_target then
      if target and not target:deleted() and next_target:id() ~= target:id() then
        target:sprite():remove_node(lock_on_sprite)
        lock_on_sprite = nil
      end

      target = next_target
    end

    if not target then
      return
    end

    if locked_on and lock_on_sprite == nil then
      -- Add lock-on sprite to targeted enemy
      lock_on_sprite = target:sprite():create_node()
      lock_on_sprite:set_texture(LOCK_ON_TEXTURE)
      lock_on_sprite:set_layer(-1)
      lock_on_sprite:set_offset(0, -target:height() // 2)
      lock_on_time = 0
    elseif locked_on and lock_on_sprite and LOCK_ON_ANIMATION then
      lock_on_time = lock_on_time + 1
    else
      -- not locked_on
      target = nil
    end

    if target and not target:deleted() and lock_on_sprite then
      LOCK_ON_ANIMATION:set_state("IDLE")
      LOCK_ON_ANIMATION:set_playback(Playback.Bounce)
      LOCK_ON_ANIMATION:sync_time(lock_on_time)
      LOCK_ON_ANIMATION:apply(lock_on_sprite)
    end
  end -- component function end


  local lockon_prop = AuxProp.new()
      :require_context_start()
      :require_action(ActionType.Card)
      :require_card_time_freeze(false)
      :intercept_action(function(original_action)
        if not locked_on or not target or target:deleted() then
          return original_action
        end

        local card = original_action:copy_card_properties()
        local has_ranges = JumpLib.tags_have_ranges(card.tags)

        if has_ranges and JumpLib.tags_are_impossible_ranges(card.tags) then
          -- the chip doesn't want us to jump
          return original_action
        end

        local new_action = Action.from_card(player, card)

        if not new_action then
          -- failed to construct a new action
          return original_action
        end

        beast_attack_tile = nil

        if has_ranges then
          beast_attack_tile = JumpLib.Selectors.beast(
            card.tags,
            player:facing(),
            target,
            function(tile)
              return
                  tile:is_shareable() and
                  (tile:is_walkable() or player:ignoring_hole_tiles())
            end
          )
        end

        -- fallback
        beast_attack_tile = beast_attack_tile or target:get_tile(player:facing_away(), 1)

        return panel_step:wrap_action(new_action)
      end)

  player:add_aux_prop(lockon_prop)
end
