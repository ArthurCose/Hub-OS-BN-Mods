---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork6.Libraries.Buster
local BusterLib = require("BattleNetwork6.Libraries.Buster")
---@type dev.konstinople.library.ai
local AiLib = require("dev.konstinople.library.ai")
local IteratorLib = AiLib.IteratorLib
---@type dev.konstinople.library.chip_jump
local ChipJumpLib = require("dev.konstinople.library.chip_jump")

local copy_visuals = require("copy_visuals")
local queue_activate_animation = require("queue_activate_animation")
local queue_deactivate_animation = require("queue_deactivate_animation")

local DEACTIVATE_SFX = bn_assets.load_audio("form_deactivate.ogg")
local FLARE_TEXTURE = bn_assets.load_texture("buster_flare.png")
local FLARE_ANIM_PATH = bn_assets.fetch_animation_path("buster_flare.animation")

local MAX_LIFETIME = 60 * 12
local INITIAL_INVINCIBILITY = 60 * 4
local HIT_INVINCIBILITY = 40

local WHITE = Color.new(255, 255, 255)
local DARK_COLOR = Color.new(150, 65, 100)
local DARK_COLOR_MODE = ColorMode.Multiply

local RECLAIM_CARD_IDS = {
  "BattleNetwork6.Class01.Standard.165", -- AreaGrab
  "BattleNetwork6.Class01.Standard.165", -- AreaGrab
  "BattleNetwork6.Class01.Standard.165", -- AreaGrab
  "BattleNetwork6.Class01.Standard.166", -- GrabBanish
  "BattleNetwork6.Class01.Standard.167", -- GrabRevenge
}

local RECLAIM_WHITELIST = {
  ["BattleNetwork6.Class01.Standard.165"] = true, -- AreaGrab
  ["BattleNetwork6.Class01.Standard.166"] = true, -- GrabBanish
  ["BattleNetwork6.Class01.Standard.167"] = true, -- GrabRevenge
}

local REPAIR_CARD_IDS = {
  "BattleNetwork6.Class01.Standard.168",
}

local DARK_CARD_IDS = {
  "BattleNetwork5.Class04.Dark.001", -- Dark Sword
  -- "BattleNetwork5.Class04.Dark.004.DarkMeteors",
  "BattleNetwork5.Class04.Dark.005.DarkThunder",
}

---@class BattleNetwork.DarkAI
local Lib = {}

---@param owner Entity
local function apply_invincibility(owner, duration)
  local sprite = owner:sprite()
  local color = Color.new(0, 0, 0, 255)

  local rule = IntangibleRule.new()
  rule.duration = duration
  rule.element_weaknesses = {}
  rule.hit_weaknesses = {}

  -- handle color
  local color_component = owner:create_component(Lifetime.Scene)

  color_component.on_update_func = function()
    sprite:set_color(color)
    sprite:set_color_mode(ColorMode.Multiply)
  end

  rule.on_deactivate_func = function()
    color_component:eject()
  end

  owner:set_intangible(true, rule)
end

---@param bot Entity
local function set_delete_animation(bot)
  bot.on_delete_func = function()
    -- create component
    local TOTAL_DURATION = 50
    local i = 0

    local color = Color.new(DARK_COLOR.r, DARK_COLOR.g, DARK_COLOR.b, 255)

    local animate_component = bot:create_component(Lifetime.ActiveBattle)
    animate_component.on_update_func = function()
      i = i + 1

      if i == 1 then
        Resources.play_audio(DEACTIVATE_SFX)
      end

      local progress = i / TOTAL_DURATION

      color.a = (1.0 - progress) * 255

      if i > TOTAL_DURATION then
        bot:erase()
      end
    end

    local sprite = bot:sprite()
    local color_component = bot:create_component(Lifetime.Scene)
    color_component.on_update_func = function()
      sprite:set_shader_effect(SpriteShaderEffect.Pixelate)
      sprite:set_color_mode(DARK_COLOR_MODE)
      sprite:set_color(color)
    end
  end
end

---@param entity Entity
---@param end_idle_duration number
---@param select_tile fun(): Tile?
local function create_move_factory(entity, end_idle_duration, select_tile)
  return function()
    local action = Action.new(entity)
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
      local tile = select_tile()

      if tile then
        entity:queue_default_player_movement(tile)
      end
    end

    local move_step = action:create_step()
    move_step.on_update_func = function()
      entity:set_facing(entity:current_tile():facing())

      if not entity:is_moving() then
        move_step:complete_step()

        local animation = entity:animation()
        animation:set_state("CHARACTER_IDLE")
        animation:set_playback(Playback.Loop)
      end
    end

    local idle_time = 0

    local idle_wait_step = action:create_step()
    idle_wait_step.on_update_func = function(self)
      entity:set_facing(entity:current_tile():facing())
      idle_time = idle_time + 1

      if idle_time >= end_idle_duration then
        self:complete_step()
        return
      end

      -- allow the player to use a card
      if Player.from(entity) and entity:input_has(Input.Pressed.Use) and entity:field_card(1) then
        entity:use_card()
        self:complete_step()
      end
    end

    return action
  end
end

---@param character Entity
---@param current_tile Tile?
---@param facing Direction?
local function has_enemies_ahead(character, current_tile, facing)
  current_tile = current_tile or character:current_tile()
  facing = facing or character:facing()
  local is_ahead

  if character:facing() == Direction.Left then
    is_ahead = function(o)
      local tile = o:current_tile()
      return tile:x() < current_tile:x() and tile:y() == current_tile:y()
    end
  else
    is_ahead = function(o)
      local tile = o:current_tile()
      return tile:x() > current_tile:x() and tile:y() == current_tile:y()
    end
  end

  local enemies_ahead = false

  Field.find_characters(function(o)
    if o:hittable() and not o:is_team(character:team()) and is_ahead(o) then
      enemies_ahead = true
    end
    return false
  end)

  return enemies_ahead
end

---@param entity Entity
---@param end_idle_duration number
local function create_random_move_factory(entity, end_idle_duration)
  return create_move_factory(entity, end_idle_duration, function()
    local current_tile = entity:current_tile()
    local team = entity:team()

    -- resolve tiles
    local tiles = Field.find_tiles(function(tile)
      return entity:can_move_to(tile) and current_tile ~= tile and (tile:team() == team or tile:team() == Team.Other)
    end)

    local tiles_with_enemies_ahead = {}

    for _, tile in ipairs(tiles) do
      if has_enemies_ahead(entity, tile, tile:facing()) then
        tiles_with_enemies_ahead[#tiles_with_enemies_ahead + 1] = tile
      end
    end

    if #tiles_with_enemies_ahead > 0 and math.random(4) > 1 then
      tiles = tiles_with_enemies_ahead
    end

    if #tiles == 0 then
      return nil
    end

    local tile = tiles[math.random(#tiles)]
    local tile_behind = tile:get_tile(Direction.reverse(tile:facing()), 1)

    if not tile_behind or tile_behind:is_edge() then
      -- roll again
      tile = tiles[math.random(#tiles)]
    end

    if not has_enemies_ahead(entity, tile) then
      -- roll again
      tile = tiles[math.random(#tiles)]
    end

    return tile
  end)
end

local TRIPLE_BUSTER_COOLDOWNS = { 9, 8, 8, 7, 7 }

---@param entity Entity
---@param owner Entity
local function create_triple_buster_factory(entity, owner)
  return function()
    local action = Action.new(entity, "CHARACTER_SHOOT")

    local rapid_level = math.max(math.min(owner:rapid_level(), #TRIPLE_BUSTER_COOLDOWNS), 1)
    local cooldown = TRIPLE_BUSTER_COOLDOWNS[rapid_level]
    local last_frame_duration = cooldown - 5

    local frame_data = {
      { 1, 1 },
      { 2, 2 },
      { 3, 2 },
      { 1, last_frame_duration },
      { 2, 2 },
      { 3, 2 },
      { 1, last_frame_duration },
      { 2, 2 },
      { 3, 2 },
      { 1, last_frame_duration },
    }

    -- override animation
    action:override_animation_frames(frame_data)

    local hit_props = HitProps.new(
      owner:attack_level(),
      Hit.NoCounter,
      Element.None,
      entity:context()
    )

    local function spawn_spell()
      local tile_ahead = entity:get_tile(entity:facing(), 1)

      if not tile_ahead then
        return
      end

      local spell = BusterLib.create_spell(entity, true, hit_props)
      Field.spawn(spell, tile_ahead)
    end

    action:on_anim_frame(2, spawn_spell)
    action:on_anim_frame(5, spawn_spell)
    action:on_anim_frame(8, spawn_spell)

    -- set up buster attachment
    local buster_attachment = action:create_attachment("BUSTER")

    local buster_sprite = buster_attachment:sprite()
    buster_sprite:set_texture(entity:texture())
    buster_sprite:set_palette(entity:palette())
    buster_sprite:set_layer(-2)
    buster_sprite:use_root_shader()

    local buster_animation = buster_attachment:animation()
    buster_animation:copy_from(entity:animation())
    buster_animation:set_state("BUSTER", frame_data)

    -- flare attachment
    local flare_anim

    action:on_anim_frame(3, function()
      local flare_attachment = buster_attachment:create_attachment("ENDPOINT")
      local flare_sprite = flare_attachment:sprite()
      flare_sprite:set_texture(FLARE_TEXTURE)
      flare_sprite:set_layer(-3)

      flare_anim = flare_attachment:animation()
      flare_anim:load(FLARE_ANIM_PATH)
      flare_anim:set_state("DEFAULT")

      flare_anim:apply(flare_sprite)
    end)
    action:on_anim_frame(6, function()
      flare_anim:set_state("DEFAULT")
    end)
    action:on_anim_frame(9, function()
      flare_anim:set_state("DEFAULT")
    end)

    return action
  end
end

local function card_props_from_ids(ids)
  local cached = {}
  ---@type CardProperties[]
  local props_list = {}

  for i, id in ipairs(ids) do
    local props = cached[id]

    if not props then
      props = CardProperties.from_package(id)
      cached[id] = props
    end

    props_list[i] = props
  end

  return props_list
end

local RECLAIM_CARD_PROPS = card_props_from_ids(RECLAIM_CARD_IDS)
local REPAIR_CARD_PROPS = card_props_from_ids(REPAIR_CARD_IDS)
local DARK_CARD_PROPS = card_props_from_ids(DARK_CARD_IDS)

-- adapted from the NormalNPCs
local DEFAULT_JUMP_TAGS = { "JUMP:*_-1_0_0" }

---@param user Entity
---@param card CardProperties?
local function has_enemy_in_attack_range(user, card)
  if card and card.recover > 0 and card.damage == 0 and ChipJumpLib.tags_are_impossible_ranges(card.tags) then
    return true
  end

  local targets = Field.find_characters(function(e)
    return e:hittable() and
        not user:is_team(e:team()) and
        (not e:intangible() or card ~= nil and card.hit_flags & Hit.PierceInvis ~= 0)
  end)

  if #targets == 0 then
    return false
  end

  if card and card.element == Element.Summon then
    -- avoid placing obstacles on reserved panels
    local tile_ahead = user:get_tile(user:facing(), 1)

    if tile_ahead and (tile_ahead:is_reserved() or not tile_ahead:is_walkable()) then
      return false
    end
  end

  local tags = DEFAULT_JUMP_TAGS

  if card and ChipJumpLib.tags_have_ranges(card.tags) then
    tags = card.tags

    if ChipJumpLib.tags_are_impossible_ranges(tags) then
      return true
    end
  end

  local current_tile = user:current_tile()
  local pool = ChipJumpLib.single_pool_for_tags(tags, user:facing(), targets, function(tile)
    return tile == current_tile
  end)

  return #pool > 0
end

---@param entity Entity
local function think_about_reclaiming(entity)
  local total_panels_lost = 0
  Field.find_tiles(function(tile)
    if tile:original_team() == entity:team() and tile:team() ~= entity:team() then
      total_panels_lost = total_panels_lost + 1
    end

    return false
  end)

  return math.random(6) <= total_panels_lost
end

---@param entity Entity
local function think_about_repairing(entity)
  if entity:ignoring_hole_tiles() then
    return false
  end

  local total_broken_panels = 0
  Field.find_tiles(function(tile)
    if tile:team() == entity:team() and tile:state() == TileState.Broken then
      total_broken_panels = total_broken_panels + 1
    end

    return false
  end)

  return math.random(8) <= total_broken_panels
end

---@param entity Entity
---@param folder CardProperties[]?
local function create_random_card_factory(entity, folder)
  local standard_pool, dark_pool, reclaim_pool
  local ailments = Hit.ailments()

  if folder then
    standard_pool = {}
    dark_pool = {}
    reclaim_pool = {}

    for _, card in ipairs(folder) do
      if RECLAIM_WHITELIST[card.package_id] then
        reclaim_pool[#reclaim_pool + 1] = card
      elseif card.card_class == CardClass.Dark or card.hit_flags & ailments ~= 0 then
        dark_pool[#dark_pool + 1] = card
      else
        standard_pool[#standard_pool + 1] = card
      end
    end
  else
    standard_pool = {}
    dark_pool = { table.unpack(DARK_CARD_PROPS) }
    reclaim_pool = { table.unpack(RECLAIM_CARD_PROPS) }
  end

  return function()
    local pool
    local remove_card = false

    if think_about_reclaiming(entity) then
      pool = reclaim_pool
      remove_card = true
    elseif think_about_repairing(entity) then
      pool = { table.unpack(REPAIR_CARD_PROPS) }
    elseif #dark_pool > 0 and math.random(4) == 1 then
      pool = dark_pool
    else
      pool = standard_pool
    end

    if #pool == 0 then
      return
    end

    local i = math.random(#pool)
    local card = pool[i]

    if remove_card or card.recover > 0 then
      table.remove(pool, i)
    end

    if has_enemy_in_attack_range(entity, card) then
      return Action.from_card(entity, card)
    else
      -- print("failed to use " .. card.short_name)
    end
  end
end

---This function should be called just after player_init, such as in `on_spawn_func`, to capture the player's initial folder.
---@param player Entity
function Lib.create_berserk_folder(player)
  local folder = {}
  local i = 1

  while true do
    local card = player:deck_card_properties(i)

    if not card then
      break
    end

    i = i + 1

    if RECLAIM_WHITELIST[card.package_id] then
      folder[#folder + 1] = card
    elseif card.card_class == CardClass.Standard and not card.time_freeze then
      folder[#folder + 1] = card
    elseif card.card_class == CardClass.Dark then
      folder[#folder + 1] = card
    end
  end

  return folder
end

---@class BattleNetwork.DarkAI.BerserkOptions
---@field duration number?
---@field folder CardProperties[]?

---@param owner Entity must be a player entity
---@param options BattleNetwork.DarkAI.BerserkOptions
function Lib.go_berserk(owner, options)
  -- prevent damage
  -- local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.Always)
  -- defense_rule.defense_func = function(defense, attacker, defender, hit_props)
  --   defense:block_damage()
  -- end
  -- owner:add_defense_rule(defense_rule)

  -- recov 25%
  owner:set_health(owner:health() + owner:max_health() // 4)

  -- reduce damage taken
  local defense_aux_prop = AuxProp.new()
      :decrease_hit_damage("DAMAGE / 2")
  owner:add_aux_prop(defense_aux_prop)

  local function create_soul()
    local soul = Artifact.new(owner:team())
    copy_visuals(soul, owner)
    Field.spawn(soul, owner:current_tile())

    local soul_sprite = soul:sprite()
    local soul_color_component = soul:create_component(Lifetime.Scene)
    soul_color_component.on_update_func = function()
      soul_sprite:set_color(DARK_COLOR)
      soul_sprite:set_color_mode(DARK_COLOR_MODE)
    end

    return soul
  end

  local soul = create_soul()

  queue_activate_animation(soul):on_end(function()
    soul:delete()

    local ai = Lib.apply_dark_ai(owner, owner, options and options.folder)
    local remaining_time = (options and options.duration) or MAX_LIFETIME
    local FADE_INTERVAL = 30
    local FADE_THRESHOLD = FADE_INTERVAL * 6

    -- apply color
    local sprite = owner:sprite()

    local color_component = owner:create_component(Lifetime.Scene)
    color_component.on_update_func = function()
      if owner:deleted() then
        -- avoid overwriting the delete animation's color component
        color_component:eject()
        return
      end

      if remaining_time > FADE_THRESHOLD then
        sprite:set_color(DARK_COLOR)
        sprite:set_color_mode(DARK_COLOR_MODE)
        return
      end

      local t = FADE_THRESHOLD - remaining_time
      local progress = math.sin(t / FADE_INTERVAL * math.pi * 2)

      local color = Color.mix(DARK_COLOR, WHITE, progress)

      sprite:set_color(color)
      sprite:set_color_mode(DARK_COLOR_MODE)
    end


    -- limit duration
    local timer_component = owner:create_component(Lifetime.ActiveBattle)
    timer_component.on_update_func = function()
      if owner:deleted() then
        timer_component:eject()
        return
      end

      if remaining_time > 0 then
        remaining_time = remaining_time - 1
        return
      end

      timer_component:eject()
      color_component:eject()
      ai:eject()

      queue_deactivate_animation(owner, create_soul):on_end(function()
        -- owner:remove_defense_rule(defense_rule)
        owner:remove_aux_prop(defense_aux_prop)
      end)
    end
  end)
end

---@param owner Entity must be a Player entity
---@param options BattleNetwork.DarkAI.BerserkOptions?
function Lib.spawn_dark_ally(owner, options)
  owner:cancel_actions()

  -- build dark ai bot
  local bot = Character.new(owner:team())
  copy_visuals(bot, owner)
  bot:set_auto_reserve(true)
  bot:enable_sharing_tile(true)
  Field.spawn(bot, owner:current_tile())

  local sprite = bot:sprite()

  local color_component = bot:create_component(Lifetime.Scene)
  color_component.on_update_func = function()
    if bot:deleted() then
      -- avoid overwriting the delete animation's color component
      color_component:eject()
      return
    end

    sprite:set_color(DARK_COLOR)
    sprite:set_color_mode(DARK_COLOR_MODE)
  end

  -- drag the character if they're on the same panel and see if we should be deleted
  local lifetime = 0
  local max_lifetime = (options and options.duration) or math.huge

  bot.on_update_func = function()
    if owner:deleted() or lifetime > max_lifetime then
      bot:delete()
      return
    end

    if TurnGauge.frozen() then
      return
    end

    lifetime = lifetime + 1

    if not owner:is_dragged() and bot:current_tile() == owner:current_tile() then
      local tile_behind = owner:get_tile(bot:facing_away(), 1)

      if not owner:can_move_to(tile_behind) then
        owner:apply_status(Hit.Root, 16)
        return
      end

      owner:drag(bot:facing_away(), Field.width())
      apply_invincibility(owner, HIT_INVINCIBILITY)
    end
  end

  local reserve_exclude_list = { bot:id() }
  bot.can_move_to_func = function(tile)
    return
        not owner:deleted() and
        (tile:team() == bot:team() or tile:team() == Team.Other) and
        (owner:ignoring_hole_tiles() or tile:is_walkable()) and
        not tile:is_reserved(reserve_exclude_list)
  end

  set_delete_animation(bot)

  queue_activate_animation(bot):on_end(function()
    owner:drag(bot:facing_away(), Field.width())
    apply_invincibility(owner, INITIAL_INVINCIBILITY)
  end)

  Lib.apply_dark_ai(bot, owner, options and options.folder)
end

---@param entity Entity
---@param owner Entity must be a Player entity
---@param folder CardProperties[]?
function Lib.apply_dark_ai(entity, owner, folder)
  local ai = AiLib.new_ai(entity)

  local random_move_factory = create_random_move_factory(entity, 5)
  local triple_buster_factory = create_triple_buster_factory(entity, owner)
  local random_card_factory = create_random_card_factory(entity, folder)

  local buster_plan = ai:create_plan()
  buster_plan:set_weight(1)
  buster_plan:set_action_iter_factory(function()
    return IteratorLib.chain(
      IteratorLib.take(1, random_move_factory),
      IteratorLib.take(1, triple_buster_factory)
    )
  end)

  local card_plan = ai:create_plan()
  card_plan:set_weight(1)
  card_plan:set_action_iter_factory(function()
    return IteratorLib.chain(
      IteratorLib.take(1, random_move_factory),
      IteratorLib.try_chain(
        IteratorLib.take(1, random_card_factory),
        IteratorLib.take(1, triple_buster_factory)
      )
    )
  end)

  -- local idle_plan = ai:create_plan()
  -- idle_plan:set_weight(1)
  -- idle_plan:set_action_iter_factory(function()
  --   return IteratorLib.take(1, random_move_factory)
  -- end)

  return ai
end

---@param owner Entity
---@param callback fun()
function Lib.prevent_deletion(owner, callback)
  -- try to avoid negative HP during auxprop steps
  local positive_aux_prop = AuxProp.new()
      :require_total_damage(Compare.GT, 0)
      :decrease_total_damage("max(DAMAGE - HEALTH, 0)")

  -- try to recover 1 HP if we're going to hit zero, to prevent deletion
  local activate_aux_prop
  activate_aux_prop =
      AuxProp.new()
      :require_projected_health("HEALTH - DAMAGE", Compare.LE, 0)
      :recover_health(1)
      :with_callback(function()
        owner:remove_aux_prop(activate_aux_prop)
        owner:remove_aux_prop(positive_aux_prop)
        callback()
      end)

  owner:add_aux_prop(positive_aux_prop)
  owner:add_aux_prop(activate_aux_prop)
end

return Lib
