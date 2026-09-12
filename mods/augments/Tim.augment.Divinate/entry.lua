local bn_assets = require("BattleNetwork.Assets")

local BUTTON_TEXTURE = Resources.load_texture("star_ui.png")
local PREVIEW_TEXTURE = Resources.load_texture("divinate_ui.png")
local FLASH_TEXTURE = Resources.load_texture("pixel.png")
local STAR_TEXTURE = Resources.load_texture("star.png")
local SPARKLE_TEXTURE = bn_assets.load_texture("battle_shine.png")
local SPARKLE_ANIM_PATH = bn_assets.fetch_animation_path("battle_shine.animation")

local SEARCH_SFX = Resources.load_audio("search.ogg")     -- while flipping
local CLANG_SFX = Resources.load_audio("low_clang.ogg")   -- on confirm
local METEOR_SFX = Resources.load_audio("star_meteor.ogg") -- shooting star
local BLINDER_SFX = Resources.load_audio("blinder.ogg")   -- shining star / black hole

local SHUFFLE_FLIPS = 9 -- visual flips before landing on the result
local FLIP_INTERVAL = 8  -- frames between flips

local BLIND_DURATION = 256 -- frames

-- shooting star config
local METEOR_INTERVAL = 60  -- frames between meteor spawns
local STAR_FALL_SPEED = 5   -- px/frame
local STAR_START_DIST = 160 -- px above the tile at spawn
local STAR_LOCK_CHANCE = 0.40 -- chance a Shooting Star meteor locks onto an enemy

-- man-made satellite config
local SATELLITE_CUSTOM = 10 -- cards viewable this turn while active

---@param augment Augment
function augment_init(augment)
  local player = augment:owner()

  -- Card button (2 slots wide, in the card-select grid). Deleted by Satellite and
  -- rebuilt on the next card select, so build_button is forward-declared here.
  local button
  local button_anim
  local preview_anim
  local build_button

  local used = false            -- already picked this card-select
  local chosen = nil            -- the outcome landed on, applied at battle start
  local applied_this_battle = false
  local hand_boost = 0          -- tracked custom-gauge boost to revert next turn
  local turn_components = {}     -- per-turn effect components to clean up next turn
  local cancer_props = {}        -- per-turn ally aux props (Cancer) to remove next turn
  local button_consumed = false  -- Satellite deleted the button; rebuild next card select

  ---------------------------------------------------------------------------
  -- confirm visuals
  ---------------------------------------------------------------------------

  -- Standard confirm: single white flash that fades out, plus the clang.
  local function confirm_flash()
    local flash_node = Hud:create_node()
    if player:is_local() then
      Resources.play_audio(CLANG_SFX, AudioBehavior.Default)
      flash_node:set_texture(FLASH_TEXTURE)
      flash_node:set_color_mode(ColorMode.Add)
      flash_node:set_color(Color.new(255, 255, 255, 255))
      flash_node:set_size(240, 160)
    end

    local flash_alpha = 255
    local comp = player:create_component(Lifetime.Scene)
    comp.on_update_func = function()
      flash_alpha = flash_alpha - 20
      if flash_alpha <= 0 then
        Hud:remove_node(flash_node)
        comp:eject()
        return
      end
      flash_node:set_color_mode(ColorMode.Add)
      flash_node:set_color(Color.new(255, 255, 255, flash_alpha))
    end
  end

  -- Blind flicker, LOCAL only (Black Hole -- only the user sees/hears it).
  -- HUD nodes render only on the local client.
  local function hud_blinder_flicker()
    if not player:is_local() then return end

    Resources.play_audio(BLINDER_SFX, AudioBehavior.NoOverlap)

    local flash_node = Hud:create_node()
    flash_node:set_texture(FLASH_TEXTURE)
    flash_node:set_color_mode(ColorMode.Add)
    flash_node:set_color(Color.new(255, 255, 255, 255))
    flash_node:set_size(240, 160)
    flash_node:set_visible(false)

    local alpha = 255
    local timer = 0
    local flashes = 0
    local comp = player:create_component(Lifetime.Scene)
    comp.on_update_func = function()
      timer = timer + 1
      if timer < 3 then return end
      timer = 0

      local visible = not flash_node:visible()
      flash_node:set_visible(visible)
      if not visible then
        flashes = flashes + 1
        alpha = math.max(0, alpha - 48)
        flash_node:set_color_mode(ColorMode.Add)
        flash_node:set_color(Color.new(255, 255, 255, alpha))
      end
      if flashes > 5 then
        Hud:remove_node(flash_node)
        comp:eject()
      end
    end
  end

  -- Blind flicker on the FIELD, seen by EVERYONE (Shining Star). A field entity
  -- is part of the shared battle sim, so it renders and plays on all clients.
  -- Mirrors the Blinder card's field flash.
  local function field_blinder_flicker()
    local edge_tile = Field.tile_at(0, Field.height() - 1)
    if not edge_tile then return end

    local artifact = Artifact.new()
    local art_sprite = artifact:sprite()
    art_sprite:set_layer(-999)
    Field.spawn(artifact, edge_tile)

    local flash_size = math.max(Field.width(), Field.height())
      * math.max(Tile:width(), Tile:height()) * 3
    local color = Resources.white_flash_color()

    local node = art_sprite:create_node()
    node:set_texture(FLASH_TEXTURE)
    node:set_layer(-999)
    node:set_origin(0.5, 0.5)
    node:set_size(flash_size, flash_size)
    node:set_visible(false)
    node:set_color(color)

    Resources.play_audio(BLINDER_SFX, AudioBehavior.NoOverlap)

    local timer = 0
    local flashes = 0
    artifact.on_update_func = function(self)
      timer = timer + 1
      if timer >= 3 and flashes <= 5 then
        local visible = not node:visible()
        node:set_visible(visible)
        if not visible then
          flashes = flashes + 1
          color.a = math.max(0, color.a - 48)
          node:set_color(color)
        end
        timer = 0
      end
      if flashes > 5 then
        self:erase()
      end
    end
  end

  ---------------------------------------------------------------------------
  -- effect helpers
  ---------------------------------------------------------------------------

  -- +damage to all of the user's non-time-freeze chips this turn.
  local function apply_card_boost(amount)
    if amount <= 0 then return end
    local cards = player:field_cards()
    for i = 1, #cards do
      local card = player:field_card(i)
      if card ~= nil and not card.time_freeze then
        card.damage = card.damage + amount
        card.boosted_damage = (card.boosted_damage or 0) + amount
        player:set_field_card(i, card)
      end
    end
  end

  local function blind_entity(entity)
    if entity and not entity:deleted() then
      entity:apply_status(Hit.Blind, BLIND_DURATION)
    end
  end

  -- Shining Star: blind every opponent. Everyone sees the flicker.
  local function blind_enemies()
    local enemies = Field.find_characters(function(e)
      return not e:is_team(player:team())
    end)
    for _, e in ipairs(enemies) do
      blind_entity(e)
    end
    field_blinder_flicker()
  end

  -- Black Hole: blind the user. Only the user sees the flicker.
  local function blind_user()
    blind_entity(player)
    hud_blinder_flicker()
  end

  local function random_enemy_tile(team)
    for _ = 1, 20 do
      local t = Field.tile_at(math.random(0, Field.width() - 1), math.random(0, Field.height() - 1))
      if t and not t:is_edge() and t:team() ~= team then
        return t
      end
    end
    return nil
  end

  -- blinking star ghost that trails behind a falling meteor
  local function create_afterimage(entity)
    local ghost = Artifact.new()
    ghost:set_texture(STAR_TEXTURE)
    local anim = ghost:animation()
    anim:load("star.animation")
    anim:set_state("STAR")
    anim:set_playback(Playback.Loop)
    local off = entity:offset()
    ghost:set_offset(off.x, off.y)
    local life = 0
    ghost.on_update_func = function(self)
      life = life + 1
      self:sprite():set_visible(life % 4 < 2)
      if life >= 8 then self:erase() end
    end
    Field.spawn(ghost, entity:current_tile())
  end

  -- sparkle burst on/around an entity
  local function create_sparkle(entity, state, range)
    state = state or "SHINE"
    range = range or 8
    local sparkle = Artifact.new()
    sparkle:set_texture(SPARKLE_TEXTURE)
    local anim = sparkle:animation()
    anim:load(SPARKLE_ANIM_PATH)
    anim:set_state(state)
    anim:on_complete(function() sparkle:delete() end)
    local off = entity:offset()
    sparkle:set_offset(off.x + math.random(-range, range), off.y + math.random(-range, range))
    Field.spawn(sparkle, entity:current_tile())
  end

  local function spawn_meteor(team, context, dir, tile, damage, lock_entity)
    local star = Spell.new(team)
    star:set_texture(STAR_TEXTURE)
    local anim = star:animation()
    anim:load("star.animation")
    anim:set_state("STAR")
    anim:set_playback(Playback.Loop)

    -- no flinch, no flash
    star:set_hit_props(HitProps.new(damage, Hit.None, Element.None, context, Drag.None))
    star:set_tile_highlight(Highlight.Flash)
    star:set_offset(-dir * STAR_START_DIST, -STAR_START_DIST)

    local sparkle_timer = 0
    star.on_update_func = function(self)
      if TurnGauge.frozen() then return end
      local off = self:offset()
      if off.y < 0 then
        self:set_offset(off.x + dir * STAR_FALL_SPEED, off.y + STAR_FALL_SPEED)
        sparkle_timer = sparkle_timer + 1
        if sparkle_timer % 6 == 0 then
          create_afterimage(self)
          create_sparkle(self)
        end
        return
      end
      -- landed: locked meteors retarget to the enemy's current tile
      if lock_entity and not lock_entity:deleted() then
        local lt = lock_entity:current_tile()
        if lt and not lt:is_edge() then self:teleport(lt) end
      end
      self:attack_tile()
      for _ = 1, 3 do create_sparkle(self, "SHINE_LONG", 12) end
      self:erase()
    end

    star.on_spawn_func = function()
      Resources.play_audio(METEOR_SFX)
    end

    Field.spawn(star, tile)
  end

  -- Shooting Star: TwinkleMeteors spawn continuously for the turn.
  -- Damage: 20 + 10 x Buster Attack.
  local function shooting_star()
    local team = player:team()
    local context = player:context()
    local dir = (player:facing() == Direction.Left) and -1 or 1

    local comp = player:create_component(Lifetime.ActiveBattle)
    local t = 0
    comp.on_update_func = function()
      t = t + 1
      if t % METEOR_INTERVAL ~= 0 then return end
      -- 30% chance to lock onto a random living enemy, else a random enemy tile
      local lock_entity = nil
      if math.random() < STAR_LOCK_CHANCE then
        local enemies = Field.find_characters(function(e)
          return not e:is_team(player:team()) and not e:deleted()
        end)
        if #enemies > 0 then lock_entity = enemies[math.random(#enemies)] end
      end
      local tile = lock_entity and lock_entity:current_tile() or random_enemy_tile(team)
      if tile and not tile:is_edge() then
        -- 30 (ATK1) to 70 (ATK5+); attack level capped at 5
        spawn_meteor(team, context, dir, tile, 20 + 10 * math.min(player:attack_level(), 5), lock_entity)
      end
    end
    turn_components[#turn_components + 1] = comp
  end

  -- Man-made Satellite (on_pick): expand the Custom gauge to SATELLITE_CUSTOM
  -- this card select. Deleting Divinate's own 2-slot card button frees those
  -- slots so the extra cards fit; boost_hand_size + the package
  -- max_hand_size_boost raise the visible count past the default 8 cap. The
  -- button returns and the boost is reverted on the next card select.
  local function satellite()
    if button and not button:deleted() then
      button:delete()
    end
    button_consumed = true

    local delta = SATELLITE_CUSTOM - player:hand_size()
    if delta > 0 then
      player:boost_hand_size(delta)
      hand_boost = hand_boost + delta
    end
  end

  -- Cancer: every ally recovers +10 HP whenever they use a chip this turn.
  -- Applied as a per-ally AuxProp; removed on the next card select.
  local function cancer()
    local allies = Field.find_characters(function(e)
      return e:is_team(player:team()) and not e:deleted()
    end)
    for _, ally in ipairs(allies) do
      local prop = AuxProp.new()
        :require_action(ActionType.Card)
        :update_context(function(context)
          local recovery = bn_assets.Recovery.new(ally, 10)
          Field.spawn(recovery, ally:current_tile())
          return context
        end)
      ally:add_aux_prop(prop)
      cancer_props[#cancer_props + 1] = { entity = ally, prop = prop }
    end
  end

  local function clear_cancer_props()
    for _, rec in ipairs(cancer_props) do
      if rec.entity and not rec.entity:deleted() then
        rec.entity:remove_aux_prop(rec.prop)
      end
    end
    cancer_props = {}
  end

  ---------------------------------------------------------------------------
  -- outcome table (the wheel shuffles through these)
  ---------------------------------------------------------------------------
  -- on_pick   : runs immediately when the wheel lands (card select)
  -- on_battle : runs once at the start of the turn's battle
  -- weight    : roll chance as a percent. These are kept to sum to 100, so each
  --             weight IS its % chance. (Math still works if they don't total
  --             100 -- odds are weight / sum -- but keep the sum at 100 to read
  --             them as percentages.) Set a weight to 0 to disable that outcome.
  local OUTCOMES = {
   { state = "PISCES",      weight = 8 },   -- dud: dissolving, formless -- no effect
   { state = "TAURUS",      weight = 13, on_battle = function() apply_card_boost(10) end }, -- +10 non-dimming null (fixed earth)
   { state = "CAPRICORN",   weight = 10, on_battle = function() apply_card_boost(30) end }, -- +30 non-dimming null (cardinal earth)
   { state = "LEO",         weight = 12, on_battle = blind_enemies }, --  blind opponent
   { state = "SCORPIO",     weight = 8,  on_battle = blind_user },    --  blind user (downside)
   { state = "SAGITTARIUS", weight = 13, on_battle = shooting_star }, --  twinkle meteors
   { state = "AQUARIUS",    weight = 6, on_pick = satellite },       --  custom -> 10
   { state = "CANCER",      weight = 10, on_battle = cancer },        --  team chip recov +10 (Moon: healing)
  }

  -- weighted random pick over OUTCOMES (respects each outcome's `weight`)
  local function pick_outcome()
    local total = 0
    for _, o in ipairs(OUTCOMES) do total = total + (o.weight or 1) end
    if total <= 0 then return OUTCOMES[math.random(#OUTCOMES)] end
    local r = math.random() * total
    for _, o in ipairs(OUTCOMES) do
      r = r - (o.weight or 1)
      if r <= 0 then return o end
    end
    return OUTCOMES[#OUTCOMES] -- float fallback
  end

  ---------------------------------------------------------------------------
  -- lifetime plumbing
  ---------------------------------------------------------------------------

  -- Reset each time card select opens ("remove on next cust open").
  local open_component = player:create_component(Lifetime.CardSelectOpen)
  open_component.on_update_func = function()
    if augment:deleted() then return end

    -- clean up last turn's ongoing effects
    for _, comp in ipairs(turn_components) do comp:eject() end
    turn_components = {}
    clear_cancer_props()

    -- revert the custom-gauge boost so it only lasts one turn
    if hand_boost > 0 then
      player:boost_hand_size(-hand_boost)
      hand_boost = 0
    end

    used = false
    chosen = nil
    applied_this_battle = false

    if button_consumed then
      -- Satellite deleted the button last turn; bring it back
      button_consumed = false
      build_button()
    else
      -- reset the button for a fresh roll
      button_anim:set_state("ON")
      preview_anim:set_state("DIVINATE")
    end
  end

  -- Apply the chosen outcome's battle effect once the turn begins.
  local battle_component = player:create_component(Lifetime.Battle)
  battle_component.on_update_func = function()
    if applied_this_battle then return end
    applied_this_battle = true

    if chosen and chosen.on_battle then
      chosen.on_battle()
    end
  end

  augment.on_delete_func = function()
    if open_component ~= nil then open_component:eject() end
    if battle_component ~= nil then battle_component:eject() end
    for _, comp in ipairs(turn_components) do comp:eject() end
    turn_components = {}
    clear_cancer_props()
  end

  build_button = function()
    -- card button, 2 slots wide (in the card-select grid area)
    button = augment:create_card_button(2)
    button:set_texture(BUTTON_TEXTURE)

    button_anim = button:animation()
    button_anim:load("star_ui.animation")
    button_anim:set_state("ON")

    -- shrink the star icon to 0.7x
    button:sprite():set_scale(1.0, 0.9)

    button:set_preview_texture(PREVIEW_TEXTURE)
    preview_anim = button:preview_animation()
    preview_anim:load("divinate_ui.animation")
    preview_anim:set_state("DIVINATE")

    button.use_func = function()
      if used then return false end
      used = true

      button_anim:set_state("USED")
      player:set_card_selection_blocked(true)

      -- Pick the result up front (weighted), then animate the wheel toward it.
      local pick = pick_outcome()

      local spinner = player:create_component(Lifetime.Scene)
      local ticks = 0
      local flips = 0

      spinner.on_update_func = function()
        ticks = ticks + 1
        if ticks % FLIP_INTERVAL ~= 0 then return end

        flips = flips + 1

        if flips < SHUFFLE_FLIPS then
          -- flash a random face while spinning
          preview_anim:set_state(OUTCOMES[math.random(#OUTCOMES)].state)
          if player:is_local() then
            Resources.play_audio(SEARCH_SFX, AudioBehavior.Default)
          end
          return
        end

        -- land on the result
        preview_anim:set_state(pick.state)
        chosen = pick

        button_anim:set_state("OFF")
        player:set_card_selection_blocked(false)

        -- confirm feedback for the roll itself (local, HUD-based). The blind
        -- outcomes play their blinder flicker/sfx at battle start instead (so
        -- it can reach everyone), see blind_enemies / blind_user.
        confirm_flash()

        -- immediate (card-select) effect, e.g. Man-made Satellite
        if pick.on_pick then
          pick.on_pick()
        end

        spinner:eject()
      end

      return true
    end
  end

  build_button()
end
