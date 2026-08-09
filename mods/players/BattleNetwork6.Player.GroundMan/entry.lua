---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

local FIXED_CARD_ID = "BattleNetwork6.Class06.Fixed.004.Falzar"

local DRILL_SPAWN = bn_assets.load_audio("drillarm1.ogg")

---@param player Entity
local function spawn_drill(player, hit_props, state_prefix, delay, tile)
  if not tile or tile:is_edge() then
    return
  end

  local spell = Spell.new(player:team())
  spell:set_facing(player:facing())
  spell:set_hit_props(hit_props)
  spell:set_texture(player:texture())

  local animation = spell:animation()
  animation:copy_from(player:animation())

  animation:set_state(state_prefix)
  animation:set_playback(Playback.Loop)

  local drill_time = 0
  local function drill_update()
    if drill_time >= 30 then
      spell:delete()
      return
    end

    if drill_time % 10 == 0 then
      spell:attack_tile()
    end

    drill_time = drill_time + 1
  end

  local remaining_movements = 2
  spell.on_update_func = function()
    spell:attack_tile()

    if delay > 0 then
      delay = delay - 1
      return
    end

    if animation:state() == state_prefix then
      animation:set_state(state_prefix .. "_MOVE")
      animation:set_playback(Playback.Loop)
      Resources.play_audio(DRILL_SPAWN)
    end

    if spell:current_tile():is_edge() then
      spell:delete()
    end

    if spell:is_moving() then
      return
    end

    if remaining_movements > 0 then
      remaining_movements = remaining_movements - 1

      local next_tile = spell:get_tile(spell:facing(), 1)
      spell:slide(next_tile, 5)
      return
    end

    spell.on_update_func = drill_update
  end

  local spawn_particle = function(_, other)
    local particle = bn_assets.HitParticle.new("BREAK")
    particle:set_offset(
      math.random(-20, 20),
      math.random(-other:height(), 0)
    )
    Field.spawn(particle, spell:current_tile())
  end

  spell.on_collision_func = function(_, other)
    local movement_offset = spell:movement_offset()
    spell:set_movement_offset(0, 0)
    spell:cancel_movement()
    spell:set_offset(movement_offset.x, movement_offset.y)


    spawn_particle(spell, other)
    spell.on_collision_func = spawn_particle
    spell.on_update_func = drill_update
  end

  Field.spawn(spell, tile)
end

---@param player Entity
function player_init(player)
  player:set_height(65.0)
  player:set_texture("battle.png")
  player:load_animation("battle.animation")

  skins:apply_on_input(player, function(alternate_index)
    if alternate_index == 1 then
      player:set_name("GrndMn\u{e001}")
    end
  end)

  player:add_aux_prop(AuxProp.new():declare_immunity(Hit.ailments() | Hit.Flinch))

  player:set_charge_position(2, -34)

  EmotionsLib.implement_supported_full(player)

  -- chip boost
  player:add_aux_prop(
    AuxProp.new()
    :require_card_time_freeze(false)
    :require_card_primary_element(Element.Break)
    :increase_card_damage(10)
  )

  player.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  player.charged_attack_func = function()
    local action = Action.new(player, "DRILL_ATTACKER")
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
      local center_tile = player:get_tile(player:facing(), 1)

      if not center_tile then
        return
      end

      local hit_props = HitProps.new(
        10 + math.min(player:attack_level(), 5) * 10,
        Hit.Flinch | Hit.PierceGuard,
        Element.Break
      )

      spawn_drill(player, hit_props, "DRILL_ARM", 14, center_tile:get_tile(Direction.Up, 1))
      spawn_drill(player, hit_props, "DRILL_HEAD", 3, center_tile)
      spawn_drill(player, hit_props, "DRILL_ARM", 27, center_tile:get_tile(Direction.Down, 1))
    end

    local step = action:create_step()
    local time = 0

    step.on_update_func = function()
      time = time + 1

      if time == 70 then
        local animation = player:animation()
        animation:set_state("CHARACTER_IDLE")
      end

      if time == 90 then
        step:complete_step()
      end
    end

    return action
  end

  -- fixed card
  local card = CardProperties.from_package(FIXED_CARD_ID, "G")
  player:set_fixed_card(card)
end
