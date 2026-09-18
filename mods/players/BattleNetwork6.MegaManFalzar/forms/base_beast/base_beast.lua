---@type BattleNetwork.Assets
local bn_assets                 = require("BattleNetwork.Assets")
local shared                    = require("../shared")
local beast_claw                = require("beast_claw.lua")

local BEASTOUT_ICON             = Resources.load_texture("beastout_icon.png")
local BEASTOUT_BUTTON_PREVIEW   = Resources.load_texture("beastout_preview.png")
local BEASTOUT_BUTTON_TEXTURE   = Resources.load_texture("beastout_button.png")
local BEASTOUT_BUTTON_ANIMATION = "beastout_button.animation"


---@param player Entity
---@param form PlayerForm
---@param base_animation_path string
return function(player, form, base_animation_path, beast_table)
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
  -- Konst will make the FeatherShoot
  -- NondimNull+30 is DONE, in shared.lua
  -- Konst is working on a library for BeastJump
  -- FalzarClaw is DONE
  -- OmniShoes is DONE, in shared.lua
  -- 3-turn limit and emowindow is DONE, in entry.lua

  beast_table.button_anim = beastout_button:animation()
  beast_table.button_anim:load(BEASTOUT_BUTTON_ANIMATION)
  beast_table.button_anim:set_state("UNSELECTED") -- unselected button shown first

  beastout_button.use_func = function(self)
    -- Important to check button hasn't already been pressed
    -- AND we aren't at the staged_item limit
    -- Also important to check the staged items are just chips,
    -- and not another Form!
    local staged_items = player:staged_items()
    local staged_chips = 0
    for i = 1, #staged_items do
      local categ = staged_items[i].category
      if (categ == "deck_card") or (categ == "card") then
        staged_chips = staged_chips + 1
      end
    end
    if not beast_table.button_pressed and staged_chips < 5 then
      beast_table.button_pressed = true
      beast_table.button_anim:set_state("SELECTED")
      player:stage_form(form, BEASTOUT_ICON)
      --if player:is_local() then Resources.play_audio(sf_server_access) end
      return true
    end
    return false
  end


  form.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  form:set_charge_with_shoot(false)
  --form.charged_attack_func = function() return end

  form.calculate_card_charge_time_func = function(self, card_properties)
    if not card_properties.time_freeze and card_properties.element == Element.None then
      return 40 -- only charge nondim null chips for FalzarClaw
    end
  end

  form.charged_card_func = function(self, card_properties)
    card_properties.damage = (player:attack_level() * 10) + 50
    return beast_claw(player, card_properties)
  end

  shared.implement_form(player, form, {
      name = "base_beast",
      is_beast = true,
      folder_path = _folder_path,
      base_animation_path = base_animation_path,
      element = Element.None,
      charge_timing = { 0 }
    },
    beast_table)
end
