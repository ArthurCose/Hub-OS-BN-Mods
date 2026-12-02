---@class SummonLib
local SummonLib = {}
SummonLib.__index = SummonLib

SummonLib._user = nil
SummonLib._owner = nil
SummonLib._rank = Rank.V1
SummonLib._summon_id = ""
SummonLib._max_health = 0
SummonLib._user_health_price = 0
SummonLib._summon_base_health = 0
SummonLib._summon_health_gain = 0
SummonLib._summon_can_float = false
SummonLib._summon_health_rank_table = {}
SummonLib._summon_rank_table = { Rank.V1 }
SummonLib._health_transfer_enabled = { false, false }
SummonLib._ranked_summoning_enabled = true

---@alias dev.GladeWoodsgrove.library.Summons SummonLib

local function debug_print(args)
  print("[SUMMON LIBRARY]" .. args)
end

function SummonLib:set_summon_base_health(health)
  if self:get_summon_max_health() > 0 then
    self._summon_base_health = math.min(self:get_summon_max_health(), health)
  else
    self._summon_base_health = health
  end
end

function SummonLib:get_summon_base_health()
  return self._summon_base_health
end

function SummonLib:set_health_values_table(table)
  self._summon_health_rank_table = table
end

function SummonLib:set_health_from_table(rank)
  if #self._summon_health_rank_table == 0 then return end

  rank = self:convert_rank_to_valid_rank(rank)

  if type(rank) ~= "number" then return end

  local data = self._summon_health_rank_table[rank]

  self:set_summon_base_health(data.base)
  self:set_summon_max_health(data.max)
end

function SummonLib:convert_rank_to_valid_rank(rank)
  if type(rank) ~= "number" then rank = 1 end

  return math.min(#self._summon_rank_table, rank)
end

function SummonLib:set_owner(owner)
  self._owner = owner
end

function SummonLib:get_owner()
  return self._owner
end

function SummonLib:enable_health_transfer(current, maximum)
  self._health_transfer_enabled = { current, maximum }
  local price = self:get_user_health_price()

  if price == 0 then self:set_user_health_price(1) end

  local gain = self:get_summon_health_gain()

  if gain == 0 then self:set_summon_health_gain(1) end
end

function SummonLib:set_health_transfer_ratio(price, gain)
  self:set_user_health_price(math.max(0, price))
  self:set_summon_health_gain(math.max(0, gain))
end

function SummonLib:health_transfer_enabled(index)
  if index > 2 or index == 0 then
    debug_print("Tried to check if health transfer was enabled, but index was invalid.")
    return false
  end

  return self._health_transfer_enabled[index]
end

function SummonLib:set_user(entity)
  if entity == nil then
    debug_print("Set User was called, but user was nil.")
    return
  end

  if entity:deleted() or entity:will_erase_eof() then
    debug_print("Set User was called, but the user is deleted.")
    return
  end

  if entity:spawned() == false then
    debug_print("Set User was called, but that entity has not been spawned.")
    return
  end

  self._user = entity:id()
end

function SummonLib:get_user()
  if self:is_user_valid() == false then
    debug_print("Get User was called but user was deleted.")
    return nil
  end

  return Field.get_entity(self._user)
end

function SummonLib:set_summon_character_id(character_id)
  self._summon_id = character_id
end

function SummonLib:set_user_health_price(price)
  self._user_health_price = math.abs(price)
end

function SummonLib:get_user_health_price()
  return self._user_health_price
end

function SummonLib:set_summon_health_gain(gain)
  self._summon_health_gain = gain
end

function SummonLib:get_summon_health_gain()
  return self._summon_health_gain
end

function SummonLib:get_summon_character_id()
  return self._summon_id
end

function SummonLib:set_summon_rank(rank)
  self._rank = rank
end

function SummonLib:get_summon_rank()
  return self._rank
end

function SummonLib:is_user_valid()
  local result = true
  local user = Field.get_entity(self._user)
  if user:deleted() or user:will_erase_eof() then result = false end
  return result
end

function SummonLib:obtain_user_summon_rank()
  if self:is_user_valid() == false then
    debug_print("Tried obtaining user summon rank, but user was deleted.")
    return 1
  end

  local user = Field.get_entity(self._user)
  local user_rank = 1
  if Player.from(user) then
    user_rank = user:recall("SUMMON_LEVEL")

    if type(user_rank) ~= "number" then
      user:remember("SUMMON_LEVEL", 1)
    end
  end

  local bonus_rank = 0
  if Player.from(user) then
    local drive_set = user:get_augment("dev.GladeWoodsgrove.SwitchDrives.SummonerSet")
    if drive_set ~= nil then
      bonus_rank = drive_set:level()
    end
  end

  user_rank = user_rank + bonus_rank

  user_rank = self:convert_rank_to_valid_rank(user_rank)

  return user_rank
end

function SummonLib:get_summon_max_health()
  local user = self:get_user()

  if user == nil then return 0 end

  if self._max_health > 0 then return self._max_health end

  return math.min(300, user:max_health() / 10)
end

function SummonLib:set_summon_max_health(max_health)
  self._max_health = max_health
end

function SummonLib:set_valid_ranks(ranks)
  self._summon_rank_table = ranks
end

function SummonLib:set_drain_can_kill_user(can_kill)
  self._drain_is_lethal = can_kill
end

function SummonLib:can_drain_kill_user()
  return self._drain_is_lethal
end

function SummonLib:set_summon_can_float(can_float)
  self._summon_can_float = can_float
end

function SummonLib:summon_can_float()
  return self._summon_can_float
end

function SummonLib:transfer_health()
  local user = self:get_user()

  if user == nil then return end

  local base = self:get_summon_base_health()
  local gain = self:get_summon_health_gain()
  local price = self:get_user_health_price()

  -- Respect rules on health drain: current
  if SummonLib:health_transfer_enabled(1) then
    -- Respect lethality rules
    if self:can_drain_kill_user() == false and user:health() < price then return false end

    -- Drain current health
    user:set_health(user:health() - price)
  end

  -- Respect rules on health drain: maximum
  if SummonLib:health_transfer_enabled(2) then
    -- Drain maximum health
    user:boost_max_health(-price)
  end

  self:set_summon_base_health(base + gain)

  return true
end

function SummonLib:enable_ranked_summon(is_enabled)
  self._ranked_summoning_enabled = is_enabled

  local user_rank = self:obtain_user_summon_rank()
  user_rank = self:convert_rank_to_valid_rank(user_rank)

  self:set_health_from_table(user_rank)

  self:set_summon_rank(user_rank)
end

function SummonLib:is_ranked_summoning_enabled()
  return self._ranked_summoning_enabled
end

function SummonLib:create_summon_action()
  local user = SummonLib:get_user()

  if user == nil then return end

  local action = Action.new(user)
  action:set_lockout(ActionLockout.new_sequence())

  action.on_execute_func = function()
    local rank = SummonLib:get_summon_rank()

    rank = self._summon_rank_table[rank]

    local summon_id = SummonLib:get_summon_character_id()

    local health_transfer_step = action:create_step()
    local summon_step = action:create_step()

    local spawn_tile = nil

    local price = self:get_user_health_price()
    local gain = self:get_summon_health_gain()

    health_transfer_step.on_update_func = function(self)
      -- Characters are able to use Summon Chips, but won't be able to input for HP buffs.
      -- Without a price to pay or a gain to the health of the summon,
      -- there is no point to this step, so complete it immediately.
      if Player.from(user) == nil or price == 0 or gain == 0 then
        self:complete_step()
        return
      end

      if not user:input_has(Input.Held.Use) or SummonLib:transfer_health() == false then
        self:complete_step()
        return
      end

      if SummonLib:get_summon_base_health() == SummonLib:get_summon_max_health() then return self:complete_step() end
    end

    summon_step.on_update_func = function(self)
      local function check_criteria(tile)
        -- Checks from RegionLocking - thanks! (from Dawn)
        if tile:is_edge() then return false end
        if not tile:is_shareable() then return false end

        -- Tile must not be reserved for movement
        if tile:is_reserved({}) then return false end

        -- Tile must be walkable
        if not tile:is_walkable() and SummonLib:summon_can_float() ~= true then return false end

        -- Tile can't have Obstacles or other Characters (incl. players) on it
        -- I think this is kind of ugly, putting a search within a search,
        -- but it was less ugly than the alternative.
        if #tile:find_entities(function(ent)
              -- Note from RegionL:
              -- Updated the NIL checks to reflect the fact that entities
              -- that AREN'T Obstacles OR Players are fine (like the DevNCP artifacts)
              return Obstacle.from(ent) ~= nil and Character.from(ent) ~= nil
            end) > 0 then
          return false
        end

        -- Lastly ensure it's our team or Team.Other
        return tile:team() == user:team() or tile:team() == Team.Other
      end

      spawn_tile = user:get_tile(user:facing(), 1)

      if Player.from(user) ~= nil and user:input_has(Input.Held.Left) then
        spawn_tile = user:get_tile(user:facing_away(), 1)
      end

      if check_criteria(spawn_tile) == false then
        local tiles = Field.find_tiles(function(tile)
          return check_criteria(tile)
        end)

        if #tiles == 0 then
          return Action.new(user)
        end

        spawn_tile = tiles[1]
      end

      self:complete_step()
    end

    action.on_action_end_func = function()
      if spawn_tile == nil then return end

      local summon = Character.from_package(summon_id, user:team(), rank)

      summon:set_owner(SummonLib:get_owner())
      summon:set_frozen(TurnGauge.frozen())

      local summon_health = self:get_summon_base_health()

      summon:set_health(math.max(1, summon_health))
      self:set_summon_max_health(math.max(1, summon_health))

      -- Spawn via arguments (entity, tile)
      Field.spawn(summon, spawn_tile)
    end
  end

  return action
end

---@return SummonLib
function SummonLib.new_summon(user, character_id, rank)
  local summon = {}
  setmetatable(summon, SummonLib)

  SummonLib:set_user(user)
  SummonLib:set_summon_character_id(character_id)

  if rank ~= nil then
    SummonLib:set_summon_rank(rank)
  end

  return summon
end

return SummonLib
