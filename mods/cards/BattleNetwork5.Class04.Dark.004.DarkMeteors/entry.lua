local bn_assets = require("BattleNetwork.Assets")

local AUDIO = bn_assets.load_audio("meteor_land.ogg")

local TEXTURE = bn_assets.load_texture("meteor.png")
local ANIM_PATH = bn_assets.fetch_animation_path("meteor.animation")

local EXPLOSION_TEXTURE = bn_assets.load_texture("ring_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("ring_explosion.animation")

local function create_impact_explosion(tile, team)
  local explosion = Spell.new(team)
  explosion:set_texture(EXPLOSION_TEXTURE)

  local new_anim = explosion:animation()
  new_anim:load(EXPLOSION_ANIM_PATH)
  new_anim:set_state("DEFAULT")

  explosion:sprite():set_layer(-2)

  explosion.on_spawn_func = function()
    if tile:can_set_state(TileState.Cracked) then tile:set_state(TileState.Cracked) end
    Field.shake(5, 18)
  end

  Field.spawn(explosion, tile)

  new_anim:on_complete(function()
    explosion:erase()
  end)
end

local function create_meteor(user, props, context)
  local meteor = Spell.new(user:team())

  meteor:set_tile_highlight(Highlight.Flash)
  meteor:set_facing(user:facing())

  meteor:set_hit_props(HitProps.from_card(props, user:context(), Drag.None))

  meteor:set_texture(TEXTURE)

  local anim = meteor:animation()
  anim:load(ANIM_PATH)
  anim:set_state("DEFAULT")
  meteor:sprite():set_layer(-2)

  local vel_x = 14
  local vel_y = 14

  if user:facing() == Direction.Left then
    vel_x = -vel_x
  end

  meteor:set_offset(-vel_x * 8, -vel_y * 8)

  meteor.on_update_func = function(self)
    local offset = self:offset()
    if offset.y < 0 then
      self:set_offset(offset.x + vel_x, offset.y + vel_y)
      return
    end

    local tile = self:current_tile()

    if tile:is_walkable() then
      self:attack_tile()
      create_impact_explosion(tile, self:team())
    end

    self:erase()
  end

  return meteor
end

function card_init(user, props)
  local action = Action.new(user)

  action:set_lockout(ActionLockout.new_async(20))

  action.on_execute_func = function()
    if Player.from(user) then
      user:boost_augment("BattleNetwork6.Bugs.CustomHPBug", 1)
    end

    local context = user:context()

    local blockers = Hit.action_blockers() | Hit.mobility_blockers()

    local function one_bits(n)
      local i, rv = 0, {}
      while n ~= 0 do
        if n & 1 == 1 then
          table.insert(rv, i)
        end
        i = i + 1
        n = n >> 1
      end
      return rv
    end

    local flag_banlist = one_bits(blockers)

    props.hit_flags = props.hit_flags & ~blockers

    for i = 1, #flag_banlist, 1 do
      if context.flags & flag_banlist[i] ~= 0 then context.flags = context.flags & ~flag_banlist[i] end

      local duration = context.status_durations[flag_banlist[i]]
      if duration ~= nil then print(duration) end

      if duration ~= nil then context.status_durations[flag_banlist[i]] = nil end
    end

    create_meteor_component(user, props, context)
  end

  return action
end

function create_meteor_component(user, props, context)
  if not user or user and user:deleted() then return end

  local meteor_component = user:create_component(Lifetime.ActiveBattle)

  local health = user:health()
  local max_health = user:max_health()

  local waves = 4
  local original_count, count = 3, 3

  local goal_mult = 0.70

  while goal_mult > 0 do
    if health <= max_health * goal_mult then
      if goal_mult > 0.25 then
        count = count + 1
        original_count = original_count + 1
      else
        waves = waves + 1
      end
    end

    goal_mult = goal_mult - 0.15
  end

  local original_wave_cooldown, wave_cooldown = 24, 24
  local initial_cooldown, original_attack_cooldown, attack_cooldown = 1, 8, 8

  meteor_component.on_update_func = function(self)
    if user:deleted() then return end

    if initial_cooldown > 0 then
      initial_cooldown = initial_cooldown - 1
      return
    end

    if wave_cooldown > 0 then
      wave_cooldown = wave_cooldown - 1
      return
    end

    if count == 0 then
      waves = waves - 1

      if waves == 0 then
        self:eject()
        return
      end

      count = original_count
      wave_cooldown = original_wave_cooldown
    end

    attack_cooldown = attack_cooldown - 1

    if attack_cooldown == 0 then
      local panel_list = Field.find_tiles(function(t)
        if t:team() == Team.Other then return true end
        if t:team() == user:team() then return false end
        if t:is_edge() then return false end

        return true
      end)

      count = count - 1
      attack_cooldown = original_attack_cooldown

      Resources.play_audio(AUDIO)

      Field.spawn(create_meteor(user, props, context), panel_list[math.random(1, #panel_list)])
    end
  end
end
