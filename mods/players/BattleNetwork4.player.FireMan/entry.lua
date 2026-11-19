local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")
local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

-- Flame assets (shared, same ones the flamethrower card uses)
local flame_texture = bn_assets.load_texture("bn6_flame_thrower.png")
local flame_animation_path = bn_assets.fetch_animation_path("bn6_flame_thrower.animation")
local hit_texture = bn_assets.load_texture("bn6_hit_effects.png")
local hit_anim_path = bn_assets.fetch_animation_path("bn6_hit_effects.animation")
local FLAME_AUDIO = bn_assets.load_audio("fireburn.ogg")

-- Fire grenade assets (same shared assets FireMan's encounter uses)
local FIRE_BOMB_SFX = bn_assets.load_audio("fire_bomb.ogg")
local FIRE_BOMB_TEXTURE = bn_assets.load_texture("bomb.png")
local FIRE_BOMB_ANIMATION_PATH = bn_assets.fetch_animation_path("bomb.animation")
local FIRE_BOMB_SHADOW_TEXTURE = bn_assets.load_texture("bomb_shadow.png")
local FLAME_RINGS_TEXTURE = bn_assets.load_texture("flame_rings.png")
local FLAME_RINGS_ANIMATION_PATH = bn_assets.fetch_animation_path("flame_rings.animation")

-- Number of grenades the special throws, and how long the fire they leave lasts.
local BOMB_COUNT = 3
local FLAME_RING_DURATION = 240

-- Damage scales linearly with attack level (keeps rising past 5, up to atk10+).
-- Values at atk1..5 / atk10:
--   charge:       40, 65, 90, 115, 140  ... 265
--   special:      10, 20, 30, 40, 50    ... 100
--   chip charge:  20, 40, 60, 80, 100   ... 200
local function charge_damage(level) return 15 + level * 25 end
local function special_damage(level) return level * 10 end
local function chip_charge_damage(level) return level * 20 end

-- HUD icon above the player: DEFAULT when the special is ready, DOWN on cooldown.
local SPEC_ICON_TEXTURE = Resources.load_texture("spec_up.png")
local SPEC_ICON_ANIM = "spec_up.animation"

-- Chip-charge fire tower assets (fire_tower is shared).
local FIRE_TOWER_TEXTURE = bn_assets.load_texture("fire_tower.png")
local FIRE_TOWER_ANIMATION_PATH = bn_assets.fetch_animation_path("fire_tower.animation")
local FIRE_TOWER_AUDIO = bn_assets.load_audio("dragon4.ogg")

-- FireTower chip-charge tuning.
local TOWER_LIFETIME = 75         -- frames each tower stays before despawning
local TOWER_SPAWN_NEXT_EARLY = 45 -- spawn the next tower this many frames before it leaves

-- Copied from dev.delta.card.flamethrower: a single looping flame tile that
-- attacks whatever entity is standing on it.
local function create_flame_spell(user, props)
  local spell = Spell.new(user:team())

  local animation = spell:animation()

  spell:set_hit_props(
    HitProps.from_card(
      props,
      user:context(),
      Drag.None
    )
  )

  spell:set_texture(flame_texture)

  animation:load(flame_animation_path)
  animation:set_state("0")
  animation:set_playback(Playback.Loop)

  local sprite = spell:sprite()
  sprite:set_layer(-2)

  animation:apply(sprite)

  spell:set_facing(user:facing())

  spell.on_collision_func = function(self, other)
    local fx = Spell.new(self:team())
    fx:set_texture(hit_texture)

    local anim = fx:animation()
    local fx_sprite = fx:sprite()

    anim:load(hit_anim_path)
    anim:set_state("FIRE")

    fx_sprite:set_layer(-3)

    -- Scatter the hit effect up the enemy's body: a random vertical offset
    -- within half of the enemy's height (measured up from the tile floor).
    local mid = other:height() / 2
    local rand_y = (math.random() * 2 - 1) * mid
    fx_sprite:set_offset(0, -mid + rand_y)

    anim:apply(fx_sprite)
    anim:on_complete(function()
      fx:erase()
    end)

    Field.spawn(fx, other:current_tile())
  end

  spell.on_update_func = function(self)
    self:current_tile():attack_entities(self)
  end

  return spell
end

-- Copied from the flamethrower card: play the recede animation, then erase.
local function despawn_flame(flame)
  if flame == nil or flame:deleted() then return end

  local anim = flame:animation()
  anim:set_playback(Playback.Once)
  anim:set_state("1")
  anim:apply(flame:sprite())
  anim:on_complete(function()
    if not flame:deleted() then flame:erase() end
  end)
end

-- === Fire grenade special (adapted from FireMan's encounter) ===

-- A fire hit spark, offset randomly across the target's body.
local function spawn_hit_artifact(character, offset_y)
  local artifact = Artifact.new()
  artifact:set_facing(Direction.Right)
  artifact:set_never_flip()
  artifact:set_texture(hit_texture)

  artifact:load_animation(hit_anim_path)
  local anim = artifact:animation()
  anim:set_state("FIRE")
  anim:apply(artifact:sprite())

  anim:on_complete(function()
    artifact:erase()
  end)

  local tile_width = Tile:width()
  artifact:set_offset(
    math.random(-tile_width, tile_width) // 2,
    offset_y or 0
  )

  Field.spawn(artifact, character:current_tile())
end

-- Lingering flame left where a grenade lands; attacks its tile until it expires.
local function create_fire_ring(team, duration, hit_props)
  local spell = Spell.new(team)
  spell:set_facing(Direction.Right)
  spell:set_never_flip()
  spell:set_hit_props(hit_props)
  spell:set_texture(FLAME_RINGS_TEXTURE)

  local animation = spell:animation()
  animation:load(FLAME_RINGS_ANIMATION_PATH)
  animation:set_state("DEFAULT")
  animation:set_playback(Playback.Loop)

  local remaining_time = duration

  spell.on_update_func = function()
    remaining_time = remaining_time - 1

    if remaining_time <= 0 or not spell:current_tile():is_walkable() then
      spell:erase()
    else
      spell:attack_tile()
    end
  end

  spell.on_collision_func = function(_, other)
    spawn_hit_artifact(other)
    spell:erase()
  end

  return spell
end

-- Throw a single grenade to target_tile; it hits on landing then leaves fire.
local function spawn_fire_bomb(entity, target_tile, damage)
  local spell = Spell.new(entity:team())
  spell:set_facing(entity:facing_away())
  spell:set_shadow(FIRE_BOMB_SHADOW_TEXTURE)
  spell:set_texture(FIRE_BOMB_TEXTURE)

  local animation = spell:animation()
  animation:load(FIRE_BOMB_ANIMATION_PATH)
  animation:set_state("FIRE")

  local elevation = entity:height() // 2
  spell:set_elevation(elevation)

  local hit_props = HitProps.new(
    damage,
    Hit.Flinch,
    Element.Fire,
    entity:context(),
    Drag.None
  )
  spell:set_hit_props(hit_props)

  spell.on_spawn_func = function()
    spell:jump(target_tile, Tile:height() * 4, 60)
  end

  local tested_direct_hit = false

  spell.on_collision_func = function()
    spell:erase()
  end

  spell.on_update_func = function()
    if elevation > 0 then
      elevation = math.max(elevation - 2, 0)
      spell:set_elevation(elevation)
    end

    if spell:is_moving() then
      return
    end

    local tile = spell:current_tile()

    if not tested_direct_hit then
      -- avoid spawning a fire ring if an entity is hit by the bomb directly
      tested_direct_hit = true
      spell:attack_tile()
      return
    end

    if tile:is_walkable() then
      local fire_ring = create_fire_ring(spell:team(), FLAME_RING_DURATION, hit_props)
      Field.spawn(fire_ring, tile)
    end

    spell:erase()
  end

  Field.spawn(spell, entity:current_tile())
end

-- Special: throw BOMB_COUNT fire grenades at the enemy area, each leaving fire.
local function create_special_action(player, damage)
  local THROW_INTERVAL = 8 -- frames between each grenade throw

  local action = Action.new(player, "CHARACTER_THROW")
  action:set_lockout(ActionLockout.new_async(THROW_INTERVAL + BOMB_COUNT * THROW_INTERVAL))

  -- Aim near the nearest enemy: 33% chance to lock directly onto its tile,
  -- otherwise pick a random tile in the 3x3 block around it. Re-evaluated per
  -- throw so the bombs track the enemy as it moves; falls back to straight ahead.
  local LOCK_ON_CHANCE = 0.25

  local function tile_key(tile)
    return tile:x() .. "," .. tile:y()
  end

  -- `used` is a set of tile keys already targeted this special, so a lock-on
  -- won't drop a second bomb on a tile another bomb already claimed.
  local function pick_target(user, used)
    local team = user:team()
    local enemies = Field.find_nearest_characters(user, function(e)
      return e:team() ~= team
    end)

    local enemy = enemies[1]

    if not enemy then
      local t = user:get_tile(user:facing(), 1)
      if t and not t:is_edge() then
        return t
      end
      return
    end

    local center = enemy:current_tile()

    -- Lock-on: target the enemy's exact tile, unless it was already hit.
    if math.random() < LOCK_ON_CHANCE and not used[tile_key(center)] then
      return center
    end

    -- Otherwise scatter into the 3x3 around the enemy, skipping used tiles.
    local candidates = {}
    for y = center:y() - 1, center:y() + 1 do
      for x = center:x() - 1, center:x() + 1 do
        local tile = Field.tile_at(x, y)
        if tile and not tile:is_edge() and tile:team() ~= team
            and not used[tile_key(tile)] then
          candidates[#candidates + 1] = tile
        end
      end
    end

    if #candidates > 0 then
      return candidates[math.random(#candidates)]
    end

    -- Everything nearby is taken; fall back to the enemy's tile.
    return center
  end

  action.on_execute_func = function(self, user)
    -- Red glow overlay: a sync node that mirrors the player's pose, tinted
    -- red and drawn on top. Toggling its visibility produces the flicker
    -- without ever hiding the real player sprite.
    local glow_node = user:create_sync_node()
    local glow_sprite = glow_node:sprite()
    glow_sprite:set_texture(user:texture())
    glow_sprite:set_color_mode(ColorMode.Add)
    glow_sprite:set_color(Color.new(200, 0, 0, 255))
    glow_sprite:set_layer(-1)
    glow_sprite:set_visible(false)
    glow_node:animation():load("battle.animation")

    local used = {}
    local thrown = 0
    local flicker = 0
    local time = 0
    self.on_update_func = function()
      time = time + 1

      -- Throw one grenade every THROW_INTERVAL frames, replaying the throw each time.
      if time % THROW_INTERVAL == math.floor(THROW_INTERVAL / 2) and thrown < BOMB_COUNT then
        thrown = thrown + 1

        local anim = user:animation()
        anim:set_state("CHARACTER_THROW")
        anim:set_playback(Playback.Once)

        local tile = pick_target(user, used)
        if tile then
          used[tile:x() .. "," .. tile:y()] = true
          spawn_fire_bomb(user, tile, damage)
          Resources.play_audio(FIRE_BOMB_SFX)
        end

        -- Flash red for the throw.
        flicker = 10
      end

      -- Red flicker: toggle the glow overlay on/off every other frame.
      if flicker > 0 then
        flicker = flicker - 1
        glow_sprite:set_visible(flicker % 2 == 0)
      else
        glow_sprite:set_visible(false)
      end
    end

    self.on_action_end_func = function()
      user:remove_sync_node(glow_node)
    end
  end

  return action
end

-- === Chip charge: FireTower (from BattleNetwork1.Class01.Standard.026.FireTower) ===

-- A tower may only stand on a solid panel (never a hole or broken panel).
local function can_place_tower(tile)
  return tile ~= nil
      and tile:is_walkable()
      and tile:state() ~= TileState.Broken
      and tile:state() ~= TileState.Hole
      and tile:state() ~= TileState.PermaHole
end

-- A chaining flame tower: spawns, attacks its tile, and every SPAWN_DELAY frames
-- spawns another tower one tile ahead (toward the nearest enemy's row). It
-- appears (SPAWN), burns (LOOP), then goes away (DESPAWN).
local function create_fire_tower(user, hit_props)
  local spell = Spell.new(user:team())
  spell:set_facing(user:facing())
  spell:set_hit_props(hit_props)
  spell:set_texture(FIRE_TOWER_TEXTURE)
  spell:set_offset(0, 0)

  local spell_anim = spell:animation()
  spell_anim:load(FIRE_TOWER_ANIMATION_PATH)
  spell_anim:set_state("SPAWN")

  local LIFETIME = TOWER_LIFETIME
  local SPAWN_NEXT_AT = LIFETIME - TOWER_SPAWN_NEXT_EARLY -- chain the next tower early

  local function find_next_tower_tile(self, prev_tile, direction)
    local x = prev_tile:x()
    local y = prev_tile:y()

    local direction_filter
    if direction == Direction.Left then
      direction_filter = function(e) return e:current_tile():x() < x end
    else
      direction_filter = function(e) return e:current_tile():x() > x end
    end

    -- Note: don't require hittable() here ??? the tower applies Hit.Flash, so the
    -- target is briefly intangible; we still want to home toward its row.
    local enemies = Field.find_nearest_characters(self, function(e)
      return direction_filter(e) and e:team() ~= self:team()
    end)

    local enemy_y = (enemies[1] and enemies[1]:current_tile():y()) or y

    if enemy_y > y then
      return prev_tile:get_tile(Direction.join(direction, Direction.Down), 1)
    elseif enemy_y < y then
      return prev_tile:get_tile(Direction.join(direction, Direction.Up), 1)
    else
      return prev_tile:get_tile(direction, 1)
    end
  end

  -- Turn the tile the tower lands on into lava.
  spell.on_spawn_func = function(self)
    local tile = self:current_tile()
    if tile and tile:can_set_state(TileState.Lava) then
      tile:set_state(TileState.Lava)
    end
  end

  local frame = 0
  local spawned_next = false
  local despawning = false

  spell.on_update_func = function(self)
    frame = frame + 1

    -- Stop the tower if it ends up on a hole or broken panel.
    local cur_tile = self:current_tile()
    if not cur_tile
        or cur_tile:state() == TileState.Broken
        or cur_tile:state() == TileState.Hole
        or cur_tile:state() == TileState.PermaHole then
      if not despawning then
        despawning = true
        spell_anim:set_state("DESPAWN")
        spell_anim:on_complete(function()
          spell:erase()
        end)
      end
      return
    end

    -- Chain the next tower 15f before this one leaves.
    if frame == SPAWN_NEXT_AT and not spawned_next then
      spawned_next = true
      local tile = find_next_tower_tile(self, self:current_tile(), self:facing())

      if tile and can_place_tower(tile) then
        local new = create_fire_tower(user, hit_props)
        Resources.play_audio(FIRE_TOWER_AUDIO, AudioBehavior.NoOverlap)
        Field.spawn(new, tile)
      end
    end

    -- Despawn once it has lived its full lifetime.
    if frame >= LIFETIME and not despawning then
      despawning = true
      spell_anim:set_state("DESPAWN")
      spell_anim:on_complete(function()
        spell:erase()
      end)
    end

    self:attack_tile()
    self:current_tile():set_highlight(Highlight.Solid)
  end

  spell.can_move_to_func = function(tile)
    return true
  end

  spell_anim:on_complete(function()
    spell_anim:set_state("LOOP")
    spell_anim:set_playback(Playback.Loop)
  end)

  return spell
end

-- Chip charge: loop CHARACTER_SHOOT with the line buster attached while a
-- FireTower fires. The tower appears early (frame 2) then goes away on its own.
local function create_chip_charge_action(user, card_props)
  local DURATION = 30
  local action = Action.new(user, "CHARACTER_SHOOT")
  action:set_lockout(ActionLockout.new_async(DURATION))

  action.on_execute_func = function(self, user)
    -- Loop the shoot pose for the duration of the attack.
    local anim = user:animation()
    anim:set_state("CHARACTER_SHOOT")
    anim:set_playback(Playback.Loop)

    -- FireMan's own buster attachment (BUSTER state from battle.animation).
    local buster = self:create_attachment("BUSTER")
    local buster_sprite = buster:sprite()
    buster_sprite:set_texture(user:texture())
    buster_sprite:set_layer(-1)
    local buster_anim = buster:animation()
    buster_anim:load("battle.animation")
    buster_anim:set_state("BUSTER")
    buster_anim:set_playback(Playback.Loop)
    buster_anim:apply(buster_sprite)

    -- Inherit the chip's hit flags, but use FireMan's own fixed per-level
    -- damage. Build a plain HitProps (not from_card) so the +50 Fire "card
    -- damage" aux prop doesn't boost the tower; add Flash on top.
    local card_hit = HitProps.from_card(card_props, user:context())
    local hit_props = HitProps.new(
      chip_charge_damage(user:attack_level()),
      card_hit.flags | Hit.Flash,
      Element.Fire,
      user:context(),
      Drag.None
    )

    -- Spawn the tower early so it appears before the attack ends.
    local time = 0
    local spawned = false
    self.on_update_func = function()
      time = time + 1

      if time == 2 and not spawned then
        spawned = true
        local tile = user:get_tile(user:facing(), 1)
        if tile and can_place_tower(tile) then
          local spell = create_fire_tower(user, hit_props)
          Field.spawn(spell, tile)
          Resources.play_audio(FIRE_TOWER_AUDIO, AudioBehavior.NoOverlap)
        end
      end
    end
  end

  return action
end

-- FireMan charged attack: wind up on CHARACTER_SPECIAL for 15f, then loop
-- CHARACTER_SPECIAL_LOOP while the flame line extends one tile at a time all
-- the way to the edge tile.
local function create_charge_action(player)
  local action = Action.new(player, "CHARACTER_SPECIAL")
  action:set_lockout(ActionLockout.new_async(75))

  -- Hold the wind-up pose for the full 15 frames.
  action:override_animation_frames({ { 1, 15 } })

  local card_props = HitProps.new(charge_damage(player:attack_level()), Hit.Flinch | Hit.Flash, Element.Fire,
    player:context())

  local BUILD = 12         -- frames of CHARACTER_SPECIAL wind-up
  local SPAWN_INTERVAL = 3 -- frames between each tile the flame reaches
  local HOLD = 45          -- frames each flame burns before receding

  action.on_execute_func = function(self, user)
    local self_tile = user:current_tile()
    local facing = user:facing()

    -- Collect every tile in front of the user until the edge tile.
    local tiles = {}
    local i = 1
    while true do
      local t = self_tile:get_tile(facing, i)
      if not t or t:is_edge() then break end
      table.insert(tiles, t)
      i = i + 1
    end

    -- Each entry: { flame = spell, despawn = frame it should start receding }
    local flames = {}

    local time = 0
    self.on_update_func = function()
      time = time + 1

      if time == BUILD then
        -- Switch to the firing loop and start the burn.
        local anim = user:animation()
        anim:set_state("CHARACTER_SPECIAL_LOOP")
        anim:set_playback(Playback.Loop)
        Resources.play_audio(FLAME_AUDIO)
      end

      if time >= BUILD then
        local fire_t = time - BUILD
        -- Extend the flame line one tile every SPAWN_INTERVAL frames.
        if fire_t % SPAWN_INTERVAL == 0 then
          local idx = math.floor(fire_t / SPAWN_INTERVAL) + 1
          if tiles[idx] then
            local flame = create_flame_spell(user, card_props)

            -- Anchor the flame to the user's BUSTER point (same math the
            -- flamethrower card uses so the stream starts at the muzzle),
            -- shifted back 10px toward the player. set_offset is world-space,
            -- so flip the horizontal component when facing left (blue team).
            local buster_point = user:animation():get_point("BUSTER")
            local origin = user:sprite():origin()
            local facing_sign = user:facing() == Direction.Left and -1 or 1
            local fire_x = (buster_point.x - origin.x + 21 - Tile:width() - 21) * facing_sign
            local fire_y = buster_point.y - origin.y
            flame:set_offset(fire_x, fire_y)

            -- Give this flame its own timer so it burns out on its own,
            -- HOLD frames after it appeared. Because each tile lights up
            -- later than the last, they also die off later, one at a time.
            table.insert(flames, { flame = flame, despawn = time + HOLD })
            Field.spawn(flame, tiles[idx])
          end
        end
      end

      -- Retire any flame whose timer has run out.
      for _, entry in ipairs(flames) do
        if entry.flame and time >= entry.despawn then
          despawn_flame(entry.flame)
          entry.flame = nil
        end
      end
    end

    self.on_action_end_func = function()
      for _, entry in ipairs(flames) do
        if entry.flame and not entry.flame:deleted() then
          entry.flame:erase()
        end
      end
    end
  end

  return action
end

function player_init(player)
  player:set_height(60)
  player:set_texture("battle.png")
  player:load_animation("battle.animation")

  -- Position the charge effect at half the player's height.
  player:set_charge_position(0, -player:height() / 2)

  -- Emotion support (synchro, evil, anger, etc.).
  player:set_emotions_texture(Resources.load_texture("emotions.png"))
  player:load_emotions_animation("emotions.animation")
  player:set_emotion("DEFAULT")
  EmotionsLib.implement_supported_full(player)

  skins:apply_on_input(player, function(alternate_index)
    if alternate_index == 1 then
      player:set_name("FireMn\u{e001}")
    end
  end)

  local stab_aux_prop = AuxProp.new()
      :require_card_element(Element.Fire)
      :require_card_time_freeze(false)
      :increase_card_damage(50)
  player:add_aux_prop(stab_aux_prop)


  local lava_component = player:create_component(Lifetime.ActiveBattle)
  local time = 0
  local LAVA_HEAL_INTERVAL = 20
  lava_component.on_update_func = function()
    if player:current_tile():state() ~= TileState.Lava then
      time = 0
      return
    end

    time = time + 1

    if time % LAVA_HEAL_INTERVAL ~= 0 then
      return
    end

    local lava_heal_aux_prop = AuxProp.new()
        :recover_health(1)
        :once()
    player:add_aux_prop(lava_heal_aux_prop)
  end



  player.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  player.calculate_charge_time_func = function()
    return 75 - math.min(player:charge_level(), 5) * 5
  end

  player.charged_attack_func = function()
    return create_charge_action(player)
  end

  -- Special has a 8s cooldown between uses.
  local SPECIAL_COOLDOWN = 480
  local special_cooldown = 0

  player.on_update_func = function()
    if special_cooldown > 0 then
      special_cooldown = special_cooldown - 1
    end
  end

  -- HUD icon above the player: DEFAULT when the special is ready, DOWN otherwise.
  local spec_icon
  local spec_icon_anim
  local hud = player:create_component(Lifetime.Scene)
  local emo = player:emotion_node()
  hud.on_update_func = function()
    if not spec_icon then
      spec_icon = emo:create_node()
      spec_icon:set_texture(SPEC_ICON_TEXTURE)
      spec_icon:set_layer(-1)
      spec_icon:set_visible(true)
      spec_icon:set_offset(0, 19)

      if spec_icon.use_parent_shader then spec_icon:use_parent_shader(true) end
      if spec_icon.use_root_shader then spec_icon:use_root_shader(true) end

      spec_icon_anim = Animation.new(SPEC_ICON_ANIM)
      spec_icon_anim:set_state("DEFAULT")
      spec_icon_anim:apply(spec_icon)
    end

    local ready = special_cooldown == 0
    spec_icon_anim:set_state(ready and "DEFAULT" or "DOWN")
    spec_icon_anim:apply(spec_icon)
  end

  player.special_attack_func = function()
    -- On cooldown: return a do-nothing action so the button press is consumed
    -- without interrupting movement, chips, or the buster.
    if special_cooldown > 0 then
      local idle = Action.new(player)
      idle:set_lockout(ActionLockout.new_sequence())
      return idle
    end

    special_cooldown = SPECIAL_COOLDOWN
    return create_special_action(player, special_damage(player:attack_level()))
  end

  -- Chip charge: charge a Fire chip to convert it into a chaining FireTower.
  player.calculate_card_charge_time_func = function(self, card)
    if card.time_freeze == true then return end
    if card.damage == 0 then return end
    if card.element ~= Element.Fire and card.secondary_element ~= Element.Fire then return end

    return 100 - (2 * player:charge_level())
  end

  player.charged_card_func = function(self, card)
    return create_chip_charge_action(self, card)
  end
end
