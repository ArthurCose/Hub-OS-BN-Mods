-- BN6 MegaMan - Falzar

---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type dev.konstinople.library.panel_step
local PanelStepLib = require("dev.konstinople.library.panel_step")
---@type dev.konstinople.library.chip_jump
local JumpLib = require("dev.konstinople.library.chip_jump")

local implement_spout_form = require("forms/spout/spout.lua")
local implement_thawk_form = require("forms/thawk/thawk.lua")
local implement_tengu_form = require("forms/tengu/tengu.lua")
local implement_grnd_form = require("forms/grnd/grnd.lua")
local implement_dust_form = require("forms/dust/dust.lua")

local implement_base_beast = require("forms/base_beast/base_beast.lua")
local implement_spout_beast = require("forms/spout_beast/spout_beast.lua")
local implement_thawk_beast = require("forms/thawk_beast/thawk_beast.lua")
local implement_tengu_beast = require("forms/tengu_beast/tengu_beast.lua")
local implement_grnd_beast = require("forms/grnd_beast/grnd_beast.lua")
local implement_dust_beast = require("forms/dust_beast/dust_beast.lua")

local BASE_TEXTURE = Resources.load_texture("battle.png")
local BASE_ANIMATION_PATH = _folder_path .. "battle.animation"
local BASE_EMOTIONS_TEXTURE = Resources.load_texture("emotions.png")
local BASE_EMOTIONS_ANIMATION = _folder_path .. "emotions.animation"

local BEASTOUT_EMOTIONS_TEXTURE = Resources.load_texture("forms/base_beast/emotions.png")
local BEASTOUT_EMOTIONS_ANIMATION = "forms/base_beast/emotions.animation"
local BEASTOUT_NUMBER_TEXTURE = Resources.load_texture("beast_numbers.png")
local BEASTOUT_NUMBER_ANIMATION = _folder_path .. "beast_numbers.animation"

local LOCK_ON_TEXTURE = Resources.load_texture("lockon.png")
local LOCK_ON_ANIM_PATH = _folder_path .. "lockon.animation"
local LOCK_ON_ANIMATION = Animation.new(LOCK_ON_ANIM_PATH) -- declared here to avoid garbage data

local NULL_30 = AuxProp.new()
    :require_card_primary_element(Element.None)
    :require_card_time_freeze(false)
    :increase_card_damage(30)

local BEAST_TABLE = {        -- table to track data relevant to BeastOut, passed by reference
  beastout_active = false,   -- Boolean, tracks if BeastOut is active & the 3 turns are ticking
  base_beast_form = 0,       -- Form, BaseBeast form (relevant for some deactivations)
  selected_form_name = "",   -- String, form being selected/staged in CustScreen before activation
  active_form = 0,           -- Form, currently active form on the field. Needed for deactivations
  active_form_name = "base", -- String, name of currently active form on the field
  charges_with_shoot = 0,    -- Bool, remembers if player charges with the shoot button (augments)
  base_card_charge = 0,      -- Function, default charge card function for Mega (should be nothing?)
  base_card_charge_time = 0, -- Function, default charge card TIME function
  null_plus_30 = NULL_30,    -- AuxProp, for applying and removing (for Gregar AND Falzar)
  props_enabled = false,     -- Bool, tracks if BeastOut Props (Null+30, Shoes, Armor) are added
  button_pressed = false,    -- Bool, tracks if the BeastOut button is pressed
  button_anim = 0,           -- Animation, for animating the BeastOut button (selected vs not)
}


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


  -- Crosses
  local spout_form = player:create_form()
  implement_spout_form(player, spout_form, BASE_ANIMATION_PATH, BEAST_TABLE)
  local thawk_form = player:create_form()
  implement_thawk_form(player, thawk_form, BASE_ANIMATION_PATH, BEAST_TABLE)
  local tengu_form = player:create_form()
  implement_tengu_form(player, tengu_form, BASE_ANIMATION_PATH, BEAST_TABLE)
  local grnd_form = player:create_form()
  implement_grnd_form(player, grnd_form, BASE_ANIMATION_PATH, BEAST_TABLE)
  local dust_form = player:create_form()
  implement_dust_form(player, dust_form, BASE_ANIMATION_PATH, BEAST_TABLE)


  -- Initializing BeastOut Forms. Require the so-called Fursuit to use
  local base_beast = player:create_hidden_form()  -- IMPLEMENTED
  local spout_beast = player:create_hidden_form() -- MISSING CHIP CHARGE
  local thawk_beast = player:create_hidden_form() -- MISSING CHIP CHARGE
  local tengu_beast = player:create_hidden_form() -- MISSING CHIP CHARGE
  local grnd_beast = player:create_hidden_form()  -- MISSING CHIP CHARGE
  local dust_beast = player:create_hidden_form()  -- MISSING CHIP CHARGE

  -- Preparing BeastOut EmotionWindow
  local count_anim = Animation.new(BEASTOUT_NUMBER_ANIMATION)
  local window_count = player:emotion_node():create_node()
  window_count:set_offset(31, 0) -- Could probably do this from the .animation file

  -- PvP checker, relevant to BeastOut (similar to Tango check)
  local find_func = function(entity)
    return not player:is_team(entity:team()) and not (player:id() == entity:id())
  end

  -- intializing beast out variables on spawn
  local fursuit              -- Will check for Augments on Turn 1
  local beast_limit = 0
  local beastover_on = false -- NOT FULLY IMPLEMENTED YET
  local beast_turns = tonumber(player:recall("BEASTOUT_COUNTER"))

  player.on_spawn_func = function()
    BEAST_TABLE.charges_with_shoot = player:charges_with_shoot()
    BEAST_TABLE.base_card_charge = player.charged_card_func
    BEAST_TABLE.base_card_charge_time = player.calculate_card_charge_time_func
    -- fursuit = player:get_augment("BattleNetwork6.BeastHelm") -- Check for full set
    --   and     player:get_augment("BattleNetwork6.BeastLegs") -- If any are missing, fursuit is nil
    --   and     player:get_augment("BattleNetwork6.BeastBody")
    --   and     player:get_augment("BattleNetwork6.BeastArms")

    if player:get_augment("BattleNetwork6.BeastHelm") then beast_limit = beast_limit + 1 end
    if player:get_augment("BattleNetwork6.BeastLegs") then beast_limit = beast_limit + 1 end
    if player:get_augment("BattleNetwork6.BeastBody") then beast_limit = beast_limit + 1 end
    if player:get_augment("BattleNetwork6.BeastArms") then beast_limit = beast_limit + 1 end
    if beast_limit > 0 then fursuit = true end -- each part of the fursuit grants an extra BeastOut turn
    if beast_limit == 4 then                   -- with all the drives, BeastOver becomes available
      beastover_on = true
      beast_limit = 3
    end

    -- Turn counter mechanics
    -- - Checks for stored BEASTOUT_COUNTER value. If it doesn't exist,
    --   it's initialized as the maximum value for beast_turns (usually 3)
    --
    -- - If an enemy player exists, it means we're in PvP (similar to Tango check).
    --   In this case, beast_turns is set to its maximum value
    --
    -- - If a player removes a drive and then goes into battle, the turn counter
    --   will update accordingly
    --
    -- - If we are not in PvP, the turn counter increases by 1 for every PvE battle
    --   assuming it isn't already at the limit
    if not beast_turns then beast_turns = beast_limit end
    if beast_turns > beast_limit then beast_turns = beast_limit end
    if beast_turns < beast_limit then beast_turns = beast_turns + 1 end
    if #Field.find_players(find_func) > 0 then beast_turns = beast_limit end
    --local soul_turn = player:get_augment("BattleNetwork5.NaviCustomizer.Program35.SoulTime1")
    --if soul_turn then beast_limit = 3 + soul_turn:level() end

    if fursuit then -- may be the most insane check i've ever written
      return
    end

    window_count:set_texture(BEASTOUT_NUMBER_TEXTURE) -- display beastout turn counter
    implement_base_beast(player, base_beast, BASE_ANIMATION_PATH, BEAST_TABLE)
    implement_spout_beast(player, spout_beast, BASE_ANIMATION_PATH, BEAST_TABLE)
    implement_thawk_beast(player, thawk_beast, BASE_ANIMATION_PATH, BEAST_TABLE)
    implement_tengu_beast(player, tengu_beast, BASE_ANIMATION_PATH, BEAST_TABLE)
    implement_grnd_beast(player, grnd_beast, BASE_ANIMATION_PATH, BEAST_TABLE)
    implement_dust_beast(player, dust_beast, BASE_ANIMATION_PATH, BEAST_TABLE)
    BEAST_TABLE.base_beast_form = base_beast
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

    if BEAST_TABLE.beastout_active then
      beast_turns = beast_turns - 1

      if beast_turns == 0 then
        BEAST_TABLE.beastout_active = false
        BEAST_TABLE.active_form:deactivate()
        if BEAST_TABLE.props_enabled then
          player:set_charge_with_shoot(BEAST_TABLE.charges_with_shoot)
          player:boost_augment("HubOS.Augments.IgnoreHoles", -1)
          player:boost_augment("HubOS.Augments.IgnoreNegativeTileEffects", -1)
          player:remove_aux_prop(BEAST_TABLE.null_plus_30)
          BEAST_TABLE.props_enabled = false
        end

        if BEAST_TABLE.active_form ~= 0 then -- if the deactivate doesn't work
          player:set_texture(BASE_TEXTURE)
          player:load_animation(BASE_ANIMATION_PATH)
          player:set_emotions_texture(BASE_EMOTIONS_TEXTURE)
          player:load_emotions_animation(BASE_EMOTIONS_ANIMATION)
        end
      end
    end

    player:remember("BEASTOUT_COUNTER", beast_turns --[[@as number]])
    count_anim:set_state(tostring(beast_turns))
    count_anim:apply(window_count)
  end

  -- Function to replace staged forms when relevant (i.e., when BeastOut is active)
  -- May be temporary, might be a cleaner way to go about this
  local form_replacer = function()                         -- stage_form replaces any form currently being staged
    if BEAST_TABLE.selected_form_name == "base_beast" then -- if Cross active and player stages Beast
      if BEAST_TABLE.active_form_name == "spout" then
        player:stage_form(spout_beast)
      elseif BEAST_TABLE.active_form_name == "dust" then
        player:stage_form(dust_beast)
      elseif BEAST_TABLE.active_form_name == "grnd" then
        player:stage_form(grnd_beast)
      elseif BEAST_TABLE.active_form_name == "tengu" then
        player:stage_form(tengu_beast)
      elseif BEAST_TABLE.active_form_name == "thawk" then
        player:stage_form(thawk_beast)
      end
      --BEAST_TABLE.active_form:deactivate() print("afd formrep")
    elseif BEAST_TABLE.beastout_active then -- if BeastOut active and player stages a Cross
      if BEAST_TABLE.selected_form_name == "spout" then
        player:stage_form(spout_beast)
        spout_form:deactivate()
      elseif BEAST_TABLE.selected_form_name == "dust" then
        player:stage_form(dust_beast)
        dust_form:deactivate()
      elseif BEAST_TABLE.selected_form_name == "grnd" then
        player:stage_form(grnd_beast)
        grnd_form:deactivate()
      elseif BEAST_TABLE.selected_form_name == "tengu" then
        player:stage_form(tengu_beast)
        tengu_form:deactivate()
      elseif BEAST_TABLE.selected_form_name == "thawk" then
        player:stage_form(thawk_beast)
        thawk_form:deactivate()
      end -- note: deactivate removes Crosses from the Form Select menu
    end
  end

  -- Component to track active forms and call the replacement function if necessary
  local form_tracker = player:create_component(Lifetime.CardSelectClose)
  form_tracker.on_update_func = function()
    local staged_items = player:staged_items()
    if staged_items[1] then
      if staged_items[1].category == "form" then form_replacer() end
    end
  end


  -- BeastOut Lock-On
  local beast_attack_tile
  local enemy_list
  local target = nil
  local jumping = false

  local locked_on = false
  local lock_on_sprite = nil
  LOCK_ON_ANIMATION:set_state("IDLE")
  LOCK_ON_ANIMATION:set_playback(Playback.Bounce)

  local panel_step = PanelStepLib.new_panel_step()
  panel_step:set_dest_func(function() return beast_attack_tile end)

  local enemy_filter = function(character) return character:team() ~= player:team() end

  local lockon_cleanup = function()
    locked_on = false
    if target ~= nil and not target:deleted() then target:sprite():remove_node(lock_on_sprite) end
    lock_on_sprite = nil
    target = nil
  end

  lock_on_component.on_update_func = function(self)
    if jumping then
      LOCK_ON_ANIMATION:update()
      return
    end

    if not BEAST_TABLE.beastout_active then
      lockon_cleanup()
    else
      enemy_list = Field.find_nearest_characters(player, enemy_filter)
      if #enemy_list > 0 then
        local enemy = enemy_list[1]
        enemy_tile = enemy:current_tile()
        locked_on = true
        if target then
          if enemy:id() == target:id() then
            --print("  Preserving target.")
          else -- so, different from prior target
            target:sprite():remove_node(lock_on_sprite)
            lock_on_sprite = nil
            target = enemy
          end
        else -- so, target == nil
          target = enemy
        end
      end

      if locked_on and lock_on_sprite == nil then
        -- Add lock-on sprite to targeted enemy
        lock_on_sprite = target:sprite():create_node()
        lock_on_sprite:set_texture(LOCK_ON_TEXTURE)
        lock_on_sprite:set_layer(-1)      -- to display over the target
        lock_on_sprite:set_offset(0, -12) -- to more-or-less center it
        -- Associating the animation to the lock-on sprite
        LOCK_ON_ANIMATION:set_state("IDLE")
        LOCK_ON_ANIMATION:set_playback(Playback.Bounce)
        LOCK_ON_ANIMATION:apply(lock_on_sprite)
      elseif locked_on and lock_on_sprite and LOCK_ON_ANIMATION then
        LOCK_ON_ANIMATION:update() -- Animating the lock-on sprite
        if not target:deleted() then LOCK_ON_ANIMATION:apply(lock_on_sprite) end
      else                         -- that is, not locked_on
        target = nil
      end
    end -- if/else locking_on condition end
  end   -- component function end


  local lockon_prop = AuxProp.new()
      :require_action(ActionType.Card)
      :intercept_action(function(act)
        local act_props = act:copy_card_properties()
        local newact = Action.from_card(player, act_props)
        if newact and locked_on and (not act_props.time_freeze) then
          beast_attack_tile = target:get_tile(player:facing_away(), 1) -- fallback
          if JumpLib.tags_have_ranges(act_props.tags) then
            if JumpLib.tags_are_impossible_ranges(act_props.tags) then
              beast_attack_tile = player:current_tile()
            else
              local tentative_tile = JumpLib.Selectors.beast(card_tags, player:facing(), target,
                function(tile) return tile_jumpable(tile) end)
              if tentative_tile then beast_attack_tile = tentative_tile end
            end
          end
          local lockon_act = panel_step:wrap_action(newact)
          --lockon_cleanup()
          locked_on = false -- won't do whole cleanup so reticle stays on target
          jumping = true
          return lockon_act
        else
          return act -- so, not locked on or chip is time-freeze
        end
      end)
      :with_callback(function()
        jumping = false
      end)

  player:add_aux_prop(lockon_prop)
end
