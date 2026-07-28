---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local BUSTER_TEXTURE = bn_assets.load_texture("bn6_rolling_log_buster.png")
local BUSTER_ANIMATION_PATH = bn_assets.fetch_animation_path("bn6_rolling_log_buster.animation")

local spell_texture = bn_assets.load_texture("bn6_rolling_log.png")
local spell_anim_path = bn_assets.fetch_animation_path("bn6_rolling_log.animation")

local audio = bn_assets.load_audio("rolling_log.ogg")
local IMPACT_AUDIO = bn_assets.load_audio("explosion_defeatedboss.ogg")

---@param user Entity
---@param props CardProperties
function card_init(user, props)
  user:set_counterable(true)
  local action = Action.new(user, "CHARACTER_SHOOT")
  action:override_animation_frames({ { 1, 24 } })

  action.on_execute_func = function()
    local logs = 0

    local hit_props = HitProps.from_card(props, user:context())

    local function create_log(state, suffix, jump_tile)
      local log = Spell.new(user:team())

      log:set_hit_props(hit_props)

      log:set_texture(spell_texture)

      local anim = log:animation()

      anim:load(spell_anim_path)

      anim:set_state(state .. suffix)

      log.on_spawn_func = function()
        log:jump(jump_tile, 20, 12)
      end

      local start_y = 0
      local goal_y = 1
      if suffix == "DOWN" then
        start_y = -1
        goal_y = 0
      end

      log.on_update_func = function(self)
        if self:is_jumping() then return end

        if anim:state() ~= "ROLL_BIG_" .. suffix then
          anim:set_state("ROLL_BIG_" .. suffix)
          anim:set_playback(Playback.Loop)

          Resources.play_audio(audio)
        end

        local walkable_count = 2

        for y = start_y, goal_y, 1 do
          local check_tile = log:get_tile(Direction.Up, y)

          if check_tile:is_edge() then goto continue end
          if not check_tile:is_walkable() then walkable_count = walkable_count - 1 end

          self:attack_tile(check_tile)

          ::continue::
        end

        if self:is_moving() then return end

        if walkable_count == 0 then
          self:delete()
          return
        end

        local dest = self:get_tile(self:facing(), 1)
        self:slide(dest, 12)
      end

      log.can_move_to_func = function(tile)
        return true
      end

      log.on_attack_func = function(self, other)
        local hit_fx = bn_assets.HitParticle.new(
          "WOOD", math.random(-10, 10),
          math.random(-10, 10) - (other:height() / 2))

        Field.spawn(hit_fx, other:current_tile())
        Resources.play_audio(IMPACT_AUDIO)

        self:delete()
      end

      log.on_delete_func = function(self)
        self:erase()
      end

      return log
    end

    local attachment = action:create_attachment("BUSTER")

    attachment:sprite():set_texture(BUSTER_TEXTURE)

    local buster_animation = attachment:animation()

    buster_animation:load(BUSTER_ANIMATION_PATH)

    buster_animation:set_state("DEFAULT", {
      { 1, 3 }, { 2, 3 }, { 3, 2 }, { 4, 1 }, { 1, 3 }, { 2, 3 }, { 3, 4 }, { 3, 4 }, { 4, 1 }
    })

    buster_animation:set_playback(Playback.Once)

    local function log_logic()
      local is_top = user:get_tile(Direction.Up, 1):is_edge()
      local is_bottom = user:get_tile(Direction.Down, 1):is_edge()

      local log;
      local dest = user:get_tile(user:facing(), 2)

      if dest == nil then
        action:end_action()
        return
      end

      if is_bottom then
        dest = dest:get_tile(Direction.Up, 1)

        log = create_log("SPAWN_BIG_", "DOWN", dest)

        Field.spawn(log, user:get_tile(Direction.Up, 1))
      elseif is_top then
        dest = dest:get_tile(Direction.Down, 1)

        log = create_log("SPAWN_BIG_", "UP", dest)

        Field.spawn(log, user:get_tile(Direction.Down, 1))
      else
        if logs == 0 then
          log = create_log("SPAWN_BIG_", "UP", dest)
        elseif logs == 1 then
          log = create_log("SPAWN_BIG_", "DOWN", dest)
        end

        Field.spawn(log, user:current_tile())
      end
    end

    buster_animation:on_frame(3, function()
      user:set_counterable(false)
      log_logic()

      logs = logs + 1
    end)

    buster_animation:on_frame(7, function()
      log_logic()

      logs = logs + 1
    end)
  end
  action.on_action_end_func = function(self)
    user:set_counterable(false)
  end
  return action
end
