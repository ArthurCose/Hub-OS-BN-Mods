---@type BattleNetwork.DarkAI
local DarkAI = require("BattleNetwork.DarkAI")

local berserk_folders = {}

local artifact = Artifact.new()
Field.spawn(artifact, 0, 0)

artifact.on_update_func = function()
  artifact:delete()

  Field.find_players(function(player)
    berserk_folders[player:id()] = DarkAI.create_berserk_folder(player)
    return false
  end)
end

local chip_used = {}

---@param user Entity
function card_init(user)
  -- prevent multiple usage in one battle
  if chip_used[user:id()] then
    return
  end

  chip_used[user:id()] = true

  -- create the action
  local action = Action.new(user)

  action:set_lockout(ActionLockout.new_async(20))

  action.on_execute_func = function()
    if Player.from(user) ~= nil then
      user:boost_augment("BattleNetwork6.Bugs.WarpStep", 1)
      DarkAI.go_berserk(user, { duration = 60 * 8, folder = berserk_folders[user:id()] })
    end
  end

  return action
end
