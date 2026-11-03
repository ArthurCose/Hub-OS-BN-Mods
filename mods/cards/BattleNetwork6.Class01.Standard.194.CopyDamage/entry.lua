---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local CURSOR_TEXTURE = bn_assets.load_texture("bn6_hit_effects.png")
local CURSOR_ANIM_PATH = bn_assets.fetch_animation_path("bn6_hit_effects.animation")
local SHOOT_SFX = bn_assets.load_audio("buster_pshot.ogg")
local LOCKED_ON_SFX = bn_assets.load_audio("cursor_lockon.ogg")

local FRAME_DATA = { { 1, 1 }, { 2, 2 }, { 3, 2 }, { 4, 10 } }

local copy_hit_props = HitProps.new(0, Hit.NoCounter, Element.None)
local marked_entities = {}

---@param hit_entity Entity
local function create_cursor(hit_entity, team)
  local spell = Spell.new()
  spell:set_texture(CURSOR_TEXTURE)
  spell:set_layer(-1)

  local animation = spell:animation()
  animation:load(CURSOR_ANIM_PATH)
  animation:set_state("COPY_DAMAGE")
  animation:set_playback(Playback.Loop)

  local tracked_entities = {}
  tracked_entities[hit_entity:id()] = true
  marked_entities[hit_entity:id()] = true

  spell:on_erase(function()
    marked_entities[hit_entity:id()] = nil
  end)

  local time = 60 * 3
  spell.on_update_func = function()
    time = time - 1

    if time <= 0 then
      spell:delete()
      return
    end

    -- add defense rules to forward damage
    Field.find_characters(function(other)
      if tracked_entities[other:id()] then
        return false
      end

      tracked_entities[other:id()] = true

      if other:team() == team and other:team() ~= Team.Other then
        return false
      end

      local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

      defense_rule.defense_func = function(defense, attacker, defender, hit_props)
        if time <= 0 then
          other:remove_defense_rule(defense_rule)
          return
        end

        if marked_entities[defender:id()] then
          -- avoid recursive damage loop
          return
        end

        if defense:damage_blocked() or hit_props.damage <= 0 or hit_props.flags & Hit.Drain ~= 0 then
          return
        end

        copy_hit_props.damage = hit_props.damage

        local element = defender:element()
        local super_effective = Element.is_weak_to(element, hit_props.element)
            or Element.is_weak_to(element, hit_props.secondary_element)

        if super_effective then
          copy_hit_props.damage = copy_hit_props.damage * 2
        end

        hit_entity:hit(copy_hit_props)
      end

      other:add_defense_rule(defense_rule)

      return false
    end)
  end

  spell:create_component(Lifetime.Scene).on_update_func = function()
    if hit_entity:deleted() then
      spell:delete()
      return
    end

    hit_entity:current_tile():add_entity(spell)

    local offset = hit_entity:offset()
    local movement_offset = hit_entity:movement_offset()
    local elevation = hit_entity:elevation()
    spell:set_offset(
      offset.x + movement_offset.x,
      offset.x + movement_offset.y - elevation - hit_entity:height() // 2
    )
  end

  Field.spawn(spell, hit_entity:current_tile())
end

---@param user Entity
function card_init(user)
  local action = Action.new(user, "CHARACTER_SHOOT")
  action:override_animation_frames(FRAME_DATA)

  local buster = action:create_attachment("BUSTER")
  local buster_sprite = buster:sprite()
  buster_sprite:set_texture(user:texture())
  buster_sprite:set_palette(user:palette())
  buster_sprite:use_root_shader()
  buster_sprite:set_layer(-1)

  local buster_anim = buster:animation()
  buster_anim:copy_from(user:animation())
  buster_anim:set_state("BUSTER", FRAME_DATA)

  action.on_execute_func = function()
    Resources.play_audio(SHOOT_SFX)

    local facing = user:facing()
    local spawn_tile = user:get_tile(facing, 1)

    if not spawn_tile then
      return
    end

    local team = user:team()
    local spell = Spell.new(team)
    spell:set_hit_props(HitProps.new(0, Hit.Drain, Element.None))

    spell.on_update_func = function()
      spell:attack_tile()

      if spell:is_moving() then
        return
      end

      local next_tile = spell:get_tile(facing, 1)

      if not next_tile then
        spell:delete()
        return
      end

      spell:slide(next_tile, 2)
    end

    spell.on_attack_func = function(self, entity)
      spell:delete()

      Resources.play_audio(LOCKED_ON_SFX)
      create_cursor(entity)
    end

    Field.spawn(spell, spawn_tile)
  end

  return action
end
