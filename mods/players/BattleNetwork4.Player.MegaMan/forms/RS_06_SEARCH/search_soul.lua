local bn_assets = require("BattleNetwork.Assets")

local cursor_audio = bn_assets.load_audio("cursor_lockon.ogg")
local cursor_texture = bn_assets.load_texture("search_cursor.png")
local cursor_animation_path = bn_assets.fetch_animation_path("search_cursor.animation")

local search_rifle_audio = bn_assets.load_audio("gunner_shot.ogg")

local beep = bn_assets.load_audio("magnum_cursor.ogg")


local function get_chase_direction(entity)
  local result = Direction.None
  local direction_table = { Direction.Up, Direction.Down, Direction.Left, Direction.Right }

  local enemy_list = Field.find_nearest_characters(entity, function(character)
    if not character then return false end
    if character:deleted() or character:will_erase_eof() then return false end
    if not character:spawned() then return false end
    return character:team() ~= entity:team() and character:hittable()
  end)

  local own_tile = entity:current_tile()

  if #enemy_list > 0 then
    local target = enemy_list[1]
    local target_tile = target:current_tile()
    local own_coordinates = { x = own_tile:x(), y = own_tile:y() }
    local target_coordinates = { x = target_tile:x(), y = target_tile:y() }

    if own_coordinates == target_coordinates then
      result = direction_table[math.random(1, #direction_table)]
    elseif own_coordinates.x < target_coordinates.x then
      result = Direction.Right
    elseif own_coordinates.x > target_coordinates.x then
      result = Direction.Left
    elseif own_coordinates.y < target_coordinates.y then
      result = Direction.Down
    elseif own_coordinates.y > target_coordinates.y then
      result = Direction.Up
    end
  else
    result = direction_table[math.random(1, #direction_table)]
  end

  if own_tile:get_tile(result, 1):is_edge() then
    result = Direction.reverse(result)
  end

  return result
end

local function search_rifle(player, target)
  local action = Action.new(player, "SEARCH_RIFLE")

  action:override_animation_frames(
    {
      { 1, 7 },
      { 1, 1 },
      { 2, 3 },
      { 3, 3 },
      { 2, 3 },
      { 3, 3 },
      { 2, 3 },
      { 3, 3 },
      { 2, 3 },
      { 3, 3 },
      { 2, 3 },
      { 3, 3 },
      { 1, 1 }
    }
  )

  action:set_lockout(ActionLockout.new_animation())

  action.on_execute_func = function(self, user)
    local tile = target:current_tile()

    -- Hit Props are necessary to deal damage.
    local damage_props = HitProps.new(
      10,
      Hit.Flinch | Hit.Flash | Hit.PierceInvis | Hit.RetainIntangible,
      Element.None,
      player:context(),
      Drag.None
    )

    for i = 2, 10, 2 do
      self:on_anim_frame(i, function()
        -- Play the gun sound.
        Resources.play_audio(search_rifle_audio)

        -- If the target exists, spawn the hitbox. We don't want to spawn it otherwise.
        -- That's because the hitbox will linger and hit something else.
        if not target:deleted() and not target:will_erase_eof() then
          -- Make it our team.
          local hitbox = Hitbox.new(user:team())

          -- Use the props for damage.
          hitbox:set_hit_props(damage_props)

          -- Spawn it!
          Field.spawn(hitbox, tile)
        end
      end)
    end
  end

  return action
end

---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()

  local cursor
  local search_cursor_timer = 300

  local function create_cursor()
    cursor = Spell.new(player:team())
    cursor:set_texture(cursor_texture)
    cursor:set_layer(-5)
    cursor:set_offset(0, -10)

    local anim = cursor:animation()
    anim:load(cursor_animation_path)
    anim:set_state("SPAWN")
    anim:set_playback(Playback.Loop)

    cursor.on_delete_func = function()
      cursor:erase()
      cursor = nil
      search_cursor_timer = 300
    end

    return cursor
  end

  soul_manager:create_form({
    element = Element.None,
    required_element = Element.Cursor,
    folder_path = _folder_path,

    on_activate_func = function()
      Field.find_entities(function(entity)
        if entity:hittable() then
          entity:set_intangible(false)
        end

        return false
      end)

      player:boost_augment("dev.GladeWoodsgrove.Augments.ModularShuffle", 3)

      return function()
        player:boost_augment("dev.GladeWoodsgrove.Augments.ModularShuffle", -3)
      end
    end,

    charged_attack_func = function()
      return Buster.new(player, false, player:attack_level() * 10)
    end,

    special_attack_func = function()
      if cursor ~= nil or search_cursor_timer < 300 then
        local action = Action.new(player)
        action:set_lockout(ActionLockout.new_sequence())
        return action
      end

      local action = Action.new(player, "SEARCH_RIFLE")
      action:override_animation_frames({ { 1, 30 } })

      cursor = create_cursor()
      cursor:set_hit_props(
        HitProps.new(
          0,
          Hit.Drain,
          Element.None,
          player:context(),
          Drag.None
        )
      )

      cursor.on_update_func = function(self)
        search_cursor_timer = search_cursor_timer - 1
        if search_cursor_timer == 0 then
          self:delete()
          return
        end

        self:attack_tile()

        if self:is_moving() then return end

        local direction = get_chase_direction(self)
        local dest = self:get_tile(direction, 1)
        self:slide(dest, 60, function()
          Resources.play_audio(beep)
        end)
      end

      cursor.on_collision_func = function(self, other)
        if Character.from(other) == nil then return end

        -- Stop moving
        self:cancel_movement()

        -- Snap to the target
        self:teleport(other:current_tile())

        local anim = self:animation()

        -- Change animation state
        anim:set_state("LOCK_ON")
        anim:set_playback(Playback.Once)

        -- Play the sound.
        Resources.play_audio(cursor_audio)

        -- Queue action
        local rifle_action = search_rifle(player, other)
        rifle_action:on_end(function()
          cursor:delete()
        end)

        player:queue_action(rifle_action)
      end

      action.on_execute_func = function(self, user)
        Field.spawn(cursor, user:current_tile())
      end

      return action
    end
  })
end
