---@param augment Augment
function augment_init(augment)
  local button = augment:create_special_button()
  local animation = button:animation()

  button:set_texture("button.png")
  animation:load("button.animation")
  animation:set_state("DISABLED")

  local player = button:owner()
  local enabled = false
  local used = false

  local component = player:create_component(Lifetime.CardSelectOpen)
  component.on_update_func = function()
    enabled = false
    used = false
    animation:set_state("DISABLED")
  end

  --
  button.on_selection_change_func = function()
    if used then
      return
    end

    local items = player:staged_items()
    enabled = false

    for _, item in ipairs(items) do
      if item.category == "deck_card" then
        enabled = true
        break
      end
    end

    if enabled then
      animation:set_state("ENABLED")
    else
      animation:set_state("DISABLED")
    end
  end

  button.use_func = function()
    if not enabled then
      return false
    end

    local items = player:staged_items()
    local indices = {}

    for i = #items, 1, -1 do
      local item = items[i]

      if item.category ~= "deck_card" and item.category ~= "card" then
        break
      end

      player:pop_staged_item()
      player:boost_augment("HubOS.Augments.Hand+", 1)
      player:boost_augment("HubOS.Augments.HandMax+", 1)
      indices[#indices + 1] = item.index
    end

    table.sort(indices)

    for i = #indices, 1, -1 do
      player:remove_deck_card(indices[i])
    end

    animation:set_state("DISABLED")
    used = true
    enabled = false

    player:confirm_staged_items()

    return true
  end

  augment.on_delete_func = function()
    component:eject()
  end
end
