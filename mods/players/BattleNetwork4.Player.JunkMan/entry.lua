---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")

---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ palette = Resources.load_texture("palette2.png") })

local BANNED_CLASSES = {}
BANNED_CLASSES[CardClass.Dark] = true
BANNED_CLASSES[CardClass.Giga] = true
BANNED_CLASSES[CardClass.Mega] = true

local BANNED_TAGS = {}
BANNED_TAGS["NONRECYCLABLE"] = true

---@param player Entity
function player_init(player)
  player:set_height(38.0)
  player:set_texture("battle.png")
  player:set_palette("palette1.png")
  player:load_animation("battle.animation")

  skins:apply_on_input(player, function(alternate_index)
    if alternate_index == 1 then
      player:set_name("JunkMan\u{e001}")
    end
  end)

  local base_animation_path = "battle.animation"
  local base_charge_color = Color.new(57, 198, 243, 255)
  local immunities = Hit.Flinch
  player:add_aux_prop(AuxProp.new():declare_immunity(immunities))

  --- emotions
  EmotionsLib.implement_supported_full(player)

  player:load_animation(base_animation_path)
  player:set_fully_charged_color(base_charge_color)
  player:set_charge_position(0, -20)

  local junked_chip_list = {}
  ---@type Component[]
  local junk_components = {}

  ---@param entity Entity
  local function create_junk_managers(entity)
    local on_close_manager = entity:create_component(Lifetime.CardSelectClose)

    on_close_manager.on_update_func = function()
      local items = entity:staged_items()
      for i = 1, #items, 1 do
        local item = items[i]

        if item.category ~= "deck_card" then goto continue end

        local recycled_properties = entity:deck_card_properties(item.index)

        if
            BANNED_CLASSES[recycled_properties.card_class] or
            recycled_properties.recover > 0 or
            recycled_properties.time_freeze
        then
          goto continue
        end

        for _, tag in ipairs(recycled_properties.tags) do
          if BANNED_TAGS[tag] then goto continue end
        end

        table.insert(junked_chip_list,
          {
            card_properties = recycled_properties,
            used = false
          }
        )

        ::continue::
      end
    end

    junk_components[#junk_components + 1] = on_close_manager
  end

  local add_junk_managers = player:create_component(Lifetime.Scene)
  add_junk_managers.on_update_func = function(self)
    Field.find_players(function(p)
      create_junk_managers(p)
      return false
    end)

    self:eject()
  end

  local recycle_component

  Field.find_characters(function(character)
    if character:hittable() and not player:is_team(character) then
      create_junk_managers(character)
    end

    return false
  end)

  local junk_recycle_buttons = {}
  recycle_component = player:create_component(Lifetime.CardSelectOpen)
  recycle_component.on_update_func = function()
    while #junk_recycle_buttons > 0 do
      local button = table.remove(junk_recycle_buttons, #junk_recycle_buttons)
      if button and button:deleted() == false then button:delete() end
    end

    local shuffled = {}

    for i = 1, #junked_chip_list, 1 do
      local pos = math.random(1, #shuffled + 1)
      if junked_chip_list[i].used == false then
        table.insert(shuffled, pos, { junked = junked_chip_list[i], list_index = i })
      end
    end

    local recycle_index = 1;
    local recycle_count = 1;

    while (recycle_index <= #shuffled and recycle_count <= 2) do
      local random_chip = shuffled[recycle_index]
      local junked = random_chip.junked
      local original_index = random_chip.list_index

      if junked ~= nil and junked.used == false then
        local recycle_props = junked.card_properties

        local button = player:set_fixed_card(recycle_props, recycle_count)
        junk_recycle_buttons[#junk_recycle_buttons + 1] = button

        junked_chip_list[original_index].used = true

        recycle_count = recycle_count + 1
      end

      recycle_index = recycle_index + 1
    end
  end


  -- attacks
  player.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  player.charged_attack_func = function()
    local card_props = CardProperties.from_package("BattleNetwork6.Class01.Standard.089")
    card_props.damage = player:attack_level() * 20 + 30
    return Action.from_card(player, card_props)
  end

  local special_cd = 0
  player:create_component(Lifetime.ActiveBattle).on_update_func = function()
    if special_cd > 0 then special_cd = special_cd - 1 end
  end

  -- special attack
  player.special_attack_func = function()
    if special_cd > 0 then return end
    special_cd = 600
    local card_props = CardProperties.from_package("BattleNetwork5.Class02.Mega.007.Poltergeist")
    card_props.damage = player:attack_level() * 20 + 100
    return Action.from_card(player, card_props)
  end

  local component = player:create_component(Lifetime.CardSelectOpen)
  component.on_update_func = function()
    used = false
  end
end
