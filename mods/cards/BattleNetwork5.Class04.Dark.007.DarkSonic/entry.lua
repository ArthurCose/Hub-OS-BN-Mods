---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = Resources.load_texture("trumpy.png")
local APPEAR_SFX = bn_assets.load_audio("appear.ogg")
local MUSIC_SFX = bn_assets.load_audio("dark_sonic.ogg")
local MUSIC_INTERVAL = 64
local IDLE_DURATION = 140 -- acts as 170f cooldown, warn animation is 30f
local PLAY_DURATION = 120
local EFFECT = Hit.Paralyze
local AFFECTS_TEAM = false

local function apply_effect(team)
  Field.find_characters(function(character)
    if not character:hittable() then
      return false
    end

    if character:team() == team then
      if not AFFECTS_TEAM then
        return false
      end
    elseif AFFECTS_TEAM then
      return false
    end

    if not AFFECTS_TEAM and character:has_defense(DefensePriority.Barrier) or character:intangible() then
      return false
    end

    local aux_prop = AuxProp.new():apply_status(EFFECT, 2):once()
    character:add_aux_prop(aux_prop)

    return false
  end)
end

---@param user Entity
local function create_trumpy(user)
  local team = user:team()

  local trumpy = Obstacle.new(team)
  trumpy:set_owner(user)
  trumpy:set_facing(user:facing())
  trumpy:set_texture(TEXTURE)
  trumpy:set_health(60)

  trumpy:add_aux_prop(StandardEnemyAux.new())

  -- instantly delete when hit with a Break hit
  local break_defense = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
  break_defense.defense_func = function(defense, _, defender, hit_props)
    local break_hit = hit_props.element == Element.Break
        or hit_props.secondary_element == Element.Break
        or hit_props.flags & Hit.PierceGuard ~= 0

    if break_hit and not defense:damage_blocked() then
      defender:delete()
    end
  end
  trumpy:add_defense_rule(break_defense)

  local animation = trumpy:animation()
  animation:load("trumpy.animation")
  animation:set_state("IDLE")

  trumpy.on_delete_func = function()
    trumpy:erase()
    Field.spawn(Explosion.new(), trumpy:current_tile())
  end

  trumpy.can_move_to_func = function(tile)
    return tile:is_walkable() and tile:team() == team and not tile:is_reserved()
  end

  local time = 0
  local state_remaining_time = 0
  local music_time = 0

  trumpy.on_update_func = function()
    if TurnGauge.frozen() then
      return
    end

    time = time + 1
    music_time = music_time + 1

    if time > 2400 then
      trumpy:delete()
      return
    end

    if state_remaining_time > 0 then
      state_remaining_time = state_remaining_time - 1
    end

    local state = animation:state()

    if state == "IDLE" then
      if state_remaining_time == 0 then
        animation:set_state("WARN")
        animation:on_complete(function()
          animation:set_state("PLAY")
          animation:set_playback(Playback.Loop)

          state_remaining_time = PLAY_DURATION
          music_time = 0
          Resources.play_audio(MUSIC_SFX)
        end)
      end
    elseif state == "PLAY" then
      if state_remaining_time > 0 then
        apply_effect(team)
      else
        animation:set_state("IDLE")
        state_remaining_time = IDLE_DURATION
      end

      if music_time % MUSIC_INTERVAL == 0 then
        Resources.play_audio(MUSIC_SFX)
      end
    end
  end

  return trumpy
end

---@param user Entity
function card_init(user)
  local action = Action.new(user)

  action.on_execute_func = function()
    local tile = user:get_tile(user:facing(), 1)

    if Player.from(user) ~= nil then user:boost_augment("BattleNetwork6.Bugs.WarpStep", 1) end

    if tile and not tile:is_reserved() and tile:is_walkable() then
      Field.spawn(create_trumpy(user), tile)
      Resources.play_audio(APPEAR_SFX)
    end
  end

  return action
end
