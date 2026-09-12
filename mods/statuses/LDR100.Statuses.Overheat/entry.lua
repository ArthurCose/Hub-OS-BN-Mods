local bn_assets = require("BattleNetwork.Assets")

local FIRE_TEXTURE = bn_assets.load_texture("flame_rings.png")
local FIRE_ANIM_PATH = bn_assets.fetch_animation_path("flame_rings.animation")
local F_AUDIO = bn_assets.load_audio("fireball.ogg")
local TEXTURE = Resources.load_texture("icon.png")

local POP = Resources.load_texture("weak.png")

local function spawn_pop(entity)
  local artifact = Artifact.new()
  artifact:set_texture(POP)
  artifact:set_facing(entity:facing())
  artifact:sprite():set_layer(-1)

  local anim = artifact:animation()
  anim:load("weak.animation")
  anim:set_state("DEFAULT")
  anim:on_complete(function()
    artifact:erase()
  end)
  artifact:sprite():set_never_flip(true)

  local movement_offset = entity:movement_offset()
  artifact:set_offset(movement_offset.x, movement_offset.y - entity:height())

  Field.spawn(artifact, entity:current_tile())
end

---@param status Status
function status_init(status)
  local entity = status:owner()

  local red = Color.new(230, 30, 30)
  local black = Color.new(0, 0, 0)

  local time = 32
  local volcCD = 0
  local burnCD = 0
  local flameCD = 0
  local proc_tile = entity:current_tile()

  local function spawn_fire(user, spawn_tile)
    if not spawn_tile or spawn_tile:is_edge() then return end

    local fire = Spell.new(Team.Other)
    fire:set_texture(FIRE_TEXTURE)

    local fire_anim = fire:animation()
    fire_anim:load(FIRE_ANIM_PATH)
    fire_anim:set_state("DEFAULT")
    fire_anim:set_playback(Playback.Loop)

    local props = HitProps.new(5, Hit.Drain | Hit.PierceGround | Hit.PierceInvis | Hit.RetainIntangible, Element.None)

    fire:set_facing(user:facing())
    fire:set_hit_props(props)

    -- attack on the first frame
    fire.on_spawn_func = function()
      fire:attack_tile()
    end

    local time = 60
    local hit = false
    fire.on_update_func = function(self)
      if TurnGauge.frozen() == true then return end
      if time % 10 == 0 then self:current_tile():attack_entities(self) end
      if time <= 0 then self:delete() end
      time = time - 1
    end

    fire.on_attack_func = function(self, other)
      if not hit and burnCD == 0 then
        local vuln_prop = AuxProp.new()
            :require_hit_damage(Compare.GE, 100)
            :require_hit_flags_absent(Hit.Drain)
            :increase_hit_damage("DAMAGE / 3")
            :with_callback(function()
              spawn_pop(user)
            end)
            :once()
        other:add_aux_prop(vuln_prop)
        burnCD = 150
        hit = true
      end
    end

    Resources.play_audio(F_AUDIO)

    -- spawn the fire
    Field.spawn(fire, spawn_tile)
  end

  -- handle color
  local component = entity:create_component(Lifetime.ActiveBattle)
  local sprite = entity:sprite()

  -- Handling the overhead sprite
  local head = entity:create_node()
  head:set_texture(TEXTURE)
  head:set_offset(0, -entity:height())
  head:set_layer(-1)
  -- Animator
  local anim = Animation.new()
  anim:load("heat.animation")
  anim:set_state("DEFAULT")
  anim:apply(head)
  anim:set_playback(Playback.Loop)


  component.on_update_func = function()
    if entity:remaining_status_time(Hit.Flash) <= 0 and entity:remaining_status_time(Hit.Invincible) <= 0 then
      local progress = math.abs(time % 64 - 32) / 32
      time = time + 1

      sprite:set_color_mode(ColorMode.Add)

      local new_color = Color.mix(red, black, progress)
      new_color.a = entity:color().a
      sprite:set_color(new_color)
    end

    if entity:current_tile():state() == TileState.Grass or entity:current_tile():state() == TileState.Brambles then
      if flameCD <= 0 or not proc_tile then
        proc_tile = entity:current_tile()
        spawn_fire(entity, entity:current_tile())
        flameCD = 75
        entity:current_tile():set_state(TileState.Normal)
      end
    end
    if volcCD > 0 then volcCD = volcCD - 1 end
    if burnCD > 0 then burnCD = burnCD - 1 end
    if flameCD > 0 then flameCD = flameCD - 1 end
  end

  -- spawn_alert(entity) just so i have it incase I need it
  -- defense rule extend status and place fire on fire hit & to remove on aqua hit..
  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

  defense_rule.filter_func = function(hit_props)
    if hit_props.flags & Hit.Drain ~= 0 then
      return hit_props
    end

    if hit_props.damage >= 100 and entity:current_tile():state() == TileState.Volcano then
      spawn_fire(entity, entity:current_tile())
      entity:current_tile():set_state(TileState.Normal)
    end

    if hit_props.element == Element.Fire or hit_props.secondary_element == Element.Fire then
      if volcCD <= 0 then
        if entity:current_tile():is_walkable() then
          entity:current_tile():set_state(TileState.Volcano)
        end
        volcCD = 180
      end
      if hit_props.damage >= 100 then
        status:set_remaining_time(480)
      else
        status:set_remaining_time(math.min(480, entity:remaining_status_time(Hit.OverheatLDR) + 75))
      end
    end

    return hit_props
  end
  entity:add_defense_rule(defense_rule)

  status.on_delete_func = function()
    component:eject()
    entity:sprite():remove_node(head)
    entity:remove_defense_rule(defense_rule)
  end
end

function create_artifact(user)
  local artifact = Artifact.new()
  artifact:set_texture(BOOM_TEXT)
  artifact:set_facing(user:facing())
  artifact:sprite():set_layer(-1)

  local anim = artifact:animation()
  anim:load("fire_tower.animation")
  anim:set_state("DEFAULT")
  anim:on_complete(function()
    artifact:erase()
  end)

  Field.spawn(artifact, user:current_tile())
end
