---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")
local bn_assets = require("BattleNetwork.Assets")

local SPARKLE_TEXTURE = bn_assets.load_texture("battle_shine.png")
local SPARKLE_ANIM_PATH = bn_assets.fetch_animation_path("battle_shine.animation")

-- Twinkle Meteor tuning
local STAR_COUNT = 3            -- stars dropped
local STAR_LOCK_CHANCE = 0.20   -- chance each star (after the first) locks onto the target
local STAR_START_DIST = 160     -- px the star falls from before landing
local STAR_SPEED = 5            -- px/frame fall speed
local STAR_STAGGER = 12          -- frames between each star spawning

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })


---@param player Entity
function player_init(player)
    player:set_height(64.0)
    player:set_charge_position(4, -34)
    player:load_animation("battle.animation")
    player:set_texture("battle.png")

    skins:apply_on_input(player, function(alternate_index)
        if alternate_index == 1 then
            player:set_name("StarMan\u{e001}")
        end
    end)

    --player:boost_augment("LDR100.SwitchDrives.Gambler", 1)
    player:boost_augment("BattleNetwork6.Program12.AirShoes", 1)
    player:boost_augment("Tim.augment.Divinate", 1)
    player:ignore_negative_tile_effects(true)

    -- Divinate is a permanent augment: before each Custom, re-install it if
    -- anything stripped it (its button/roll/effects are all card-select driven).
    player:create_component(Lifetime.CardSelectOpen).on_update_func = function()
        for _, aug in ipairs(player:augments()) do
            if not aug:deleted() and aug:id() == "Tim.augment.Divinate" then
                return
            end
        end
        player:boost_augment("Tim.augment.Divinate", 1)
    end


    local base_animation_path = "battle.animation"
    local base_charge_color = Color.new(247, 214, 0, 128) -- lower alpha so the fully-charged white flicker is softer


    --- emotions
    EmotionsLib.implement_supported_full(player)

    player:load_animation(base_animation_path)

    player:set_fully_charged_color(base_charge_color)
    player:set_charge_position(0, -32) -- half of the player's 64px height

    -- +10 non-dimming null: boost only boostable (non-dimming), non-time-freeze
    -- null cards. AuxProp:increase_card_damage has no can_boost filter (it would
    -- boost dimming cards too), so boost the selected cards directly each turn.
    local null_boost_applied = false
    player:create_component(Lifetime.CardSelectOpen).on_update_func = function()
        null_boost_applied = false
    end
    player:create_component(Lifetime.Battle).on_update_func = function()
        if null_boost_applied then return end
        null_boost_applied = true
        local cards = player:field_cards()
        for i = 1, #cards do
            local card = player:field_card(i)
            if card and card.can_boost and not card.time_freeze
                and card.element == Element.None then
                card.damage = card.damage + 10
                card.boosted_damage = (card.boosted_damage or 0) + 10
                player:set_field_card(i, card)
            end
        end
    end

    -- attacks
    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end

    -- Twinkle Meteor: rains 3 stars onto a 3x3 around the enemy in front (or nearest).
    -- Star visuals + sound copied from StarManEX's stars.
    local star_meteor_sfx = Resources.load_audio("star_meteor.ogg")

    local function create_sparkle(tile, offset, state, range)
        state = state or "SHINE"
        range = range or 8
        local artifact = Artifact.new()
        artifact:set_texture(SPARKLE_TEXTURE)
        local anim = artifact:animation()
        anim:load(SPARKLE_ANIM_PATH)
        anim:set_state(state)
        anim:on_complete(function() artifact:delete() end)
        artifact:set_offset(offset.x + math.random(-range, range), offset.y + math.random(-range, range))
        Field.spawn(artifact, tile)
    end

    -- blinking star ghost trailing a falling star
    local function create_afterimage(tile, offset)
        local ghost = Artifact.new()
        ghost:set_texture(Resources.load_texture("battle.png"))
        local anim = ghost:animation()
        anim:load("battle.animation")
        anim:set_state("STAR")
        anim:set_playback(Playback.Loop)
        ghost:set_offset(offset.x, offset.y)
        local life = 0
        ghost.on_update_func = function(self)
            life = life + 1
            self:sprite():set_visible(life % 4 < 2)
            if life >= 8 then self:erase() end
        end
        Field.spawn(ghost, tile)
    end

    player.charged_attack_func = function()
        local action = Action.new(player, "CHARACTER_SWING_HAND")

        -- snapshot: stars fall on a stagger and can outlive the player entity
        local team = player:team()
        local context = player:context()
        local dir = (player:facing() == Direction.Left) and -1 or 1
        -- per star: 50 + 10 x ATK up to ATK5 (100), then +5 per level above 5
        local atk = player:attack_level()
        local damage
        if atk <= 5 then
            damage = 50 + atk * 10
        else
            damage = 100 + (atk - 5) * 5
        end

        -- find the enemy directly in front on the same row, else the nearest enemy
        local function find_target()
            local tile = player:current_tile()
            local facing = player:facing()
            local t = tile:get_tile(facing, 1)
            while t and not t:is_edge() do
                local found
                t:find_characters(function(c)
                    if c:team() ~= team and not c:deleted() and c:hittable() then
                        found = c
                    end
                    return false
                end)
                if found then return found end
                t = t:get_tile(facing, 1)
            end
            local enemies = Field.find_nearest_characters(player, function(e)
                return e:team() ~= team and not e:deleted()
            end)
            return enemies and enemies[1] or nil
        end

        local function spawn_star(land_tile, lock_entity)
            local star = Spell.new(team)
            star:set_texture(Resources.load_texture("battle.png"))
            local star_anim = star:animation()
            star_anim:load("battle.animation")
            star_anim:set_state("STAR")
            star_anim:set_playback(Playback.Loop)
            local hit_props = HitProps.new(
                damage,
                Hit.Flinch | Hit.Confuse,
                Element.None,
                context,
                Drag.None
            )
            hit_props.status_durations[Hit.Confuse] = 60  -- 1 second of confusion
            star:set_hit_props(hit_props)
            star:set_tile_highlight(Highlight.Flash)
            star:set_offset(-dir * STAR_START_DIST, -STAR_START_DIST)

            local sparkle_t = 0
            star.on_update_func = function(self)
                if TurnGauge.frozen() then return end
                local off = self:offset()
                if off.y < 0 then
                    self:set_offset(off.x + dir * STAR_SPEED, off.y + STAR_SPEED)
                    sparkle_t = sparkle_t + 1
                    if sparkle_t % 6 == 0 then
                        create_afterimage(self:current_tile(), self:offset())
                        create_sparkle(self:current_tile(), self:offset())
                    end
                    return
                end
                -- hit the ground: lock-on retarget, strike the tile once, then vanish
                if lock_entity and not lock_entity:deleted() then
                    local lt = lock_entity:current_tile()
                    if lt and not lt:is_edge() then self:teleport(lt) end
                end
                self:set_offset(0, 0)
                self:current_tile():attack_entities(self)
                for _ = 1, 3 do
                    create_sparkle(self:current_tile(), { x = 0, y = -8 }, "SHINE_LONG", 12)
                end
                self:erase()
            end
            star.on_spawn_func = function()
                Resources.play_audio(star_meteor_sfx)
            end
            Field.spawn(star, land_tile)
        end

        -- hold the last swing frame for 20 frames so the pose doesn't flash by
        local hold_t = 0
        local holding = false
        local resume_guard = nil
        local function release_hold()
            if resume_guard then
                resume_guard:eject()
                resume_guard = nil
            end
            if holding then
                holding = false
                player:animation():resume()
            end
        end

        action.on_execute_func = function()
            player:animation():set_playback(Playback.Once)

            local target = find_target()
            local center = target and not target:deleted() and target:current_tile() or nil
            if not center or center:is_edge() then
                center = player:get_tile(player:facing(), 1)
            end
            if not center or center:is_edge() then return end

            -- 3x3 candidate tiles around the target
            local candidates = {}
            for dy = -1, 1 do
                for dx = -1, 1 do
                    local t = Field.tile_at(center:x() + dx, center:y() + dy)
                    if t and not t:is_edge() then
                        candidates[#candidates + 1] = t
                    end
                end
            end
            if #candidates == 0 then return end
            for j = #candidates, 2, -1 do
                local k = math.random(j)
                candidates[j], candidates[k] = candidates[k], candidates[j]
            end

            for i = 1, STAR_COUNT do
                -- first star always locks onto the target; the rest have a 40% chance
                local lock = target and not target:deleted()
                    and (i == 1 or math.random() < STAR_LOCK_CHANCE)
                local land_tile = (lock and center) or candidates[((i - 1) % #candidates) + 1]

                local delay = (i - 1) * STAR_STAGGER
                if delay == 0 then
                    spawn_star(land_tile, lock and target or nil)
                else
                    local timer = Artifact.new()
                    local t = 0
                    timer.on_update_func = function(self)
                        if TurnGauge.frozen() then return end
                        t = t + 1
                        if t >= delay then
                            spawn_star(land_tile, lock and target or nil)
                            self:erase()
                        end
                    end
                    Field.spawn(timer, player:current_tile())
                end
            end
        end

        -- pause on the final swing frame, then hold it for 16 frames before ending
        action:on_anim_frame(4, function()
            if holding then return end
            holding = true
            hold_t = 0
            player:animation():pause()
            resume_guard = player:create_component(Lifetime.ActiveBattle)
            resume_guard.on_update_func = function()
                hold_t = hold_t + 1
                if hold_t >= 16 then release_hold() end
            end
        end)

        action.on_action_end_func = function()
            release_hold()
        end

        return action
    end
end
