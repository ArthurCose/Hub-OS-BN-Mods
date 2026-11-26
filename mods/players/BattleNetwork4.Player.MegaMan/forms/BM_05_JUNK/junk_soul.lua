local BANNED_CLASSES = {}
BANNED_CLASSES[CardClass.Dark] = true
BANNED_CLASSES[CardClass.Giga] = true

---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()

  local junked_chip_list = {}
  ---@type Component[]
  local junk_components = {}

  local function create_junk_managers(entity)
    local on_close_manager = entity:create_component(Lifetime.CardSelectClose)

    on_close_manager.on_update_func = function()
      for i = 1, #entity:staged_items(), 1 do
        local item = entity:staged_item(i)

        if item.category ~= "deck_card" then goto continue end

        local recycled_properties = entity:deck_card_properties(item.index)

        if BANNED_CLASSES[recycled_properties.card_class] then goto continue end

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

  local remaining_geists = 3
  local recycle_component

  soul_manager:create_form({
    element = Element.None,
    required_element = Element.Summon,
    folder_path = _folder_path,

    on_activate_func = function(form)
      Field.find_characters(function(character)
        if character:hittable() and not player:is_team(character) then
          local junk_paradox = AuxProp.new()
              :require_health(Compare.GE, 1)
              :apply_status(Hit.Confuse, 128)
              :once()

          character:add_aux_prop(junk_paradox)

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

            local button = form:set_fixed_card(recycle_props, recycle_count)
            junk_recycle_buttons[#junk_recycle_buttons + 1] = button

            junked_chip_list[original_index].used = true

            recycle_count = recycle_count + 1
          end

          recycle_index = recycle_index + 1
        end
      end
    end,

    on_deactivate_func = function()
      for _, component in ipairs(junk_components) do
        component:eject()
      end

      junk_components = {}
      recycle_component:eject()
    end,

    charged_attack_func = function()
      return Buster.new(player, true, player:attack_level() * 10)
    end,

    special_attack_func = function()
      if remaining_geists == 0 then
        local action = Action.new(player)
        action:set_lockout(ActionLockout.new_sequence())
        return action
      end

      remaining_geists = remaining_geists - 1

      local card_properties = CardProperties.from_package("BattleNetwork5.Class02.Mega.007.Poltergeist")

      card_properties.damage = 100
      card_properties.prevent_time_freeze_counter = true

      return Action.from_card(player, card_properties)
    end,
  })
end
