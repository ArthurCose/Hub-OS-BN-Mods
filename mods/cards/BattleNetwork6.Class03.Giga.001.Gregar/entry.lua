---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local SHOT_TEXTURE = bn_assets.load_texture("gunner_shot_burst.png")
local SHOT_ANIMATION = bn_assets.fetch_animation_path("gunner_shot_burst.animation")
local SHOT_SFX = bn_assets.load_audio("gunner_shot.ogg")

local APPEAR_SFX = bn_assets.load_audio("appear.ogg")

---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")

local NAVI_TEXTURE = Resources.load_texture("bass.png")
local NAVI_ANIM_PATH = "bass.animation"
local CAPE_TEXTURE = Resources.load_texture("cape.png")
local CAPE_ANIM_PATH = "cape.animation"

local SHADOW_TEXTURE = Resources.load_texture("shadow.png")

---@param user Entity
function card_init(user, props)
    local action = Action.new(user)
    action:set_lockout(ActionLockout.new_sequence())
    action:create_step()

    local previously_visible
    local navi ---@type Entity
    local navi_animation ---@type Animation

    ---@param entity Entity
    ---@param tile Tile
    local function spawn_shot_spell(entity, tile)
        local hit_props = HitProps.from_card(props, user:context(), Drag.None)

        local spell = Spell.new(entity:team())
        spell:set_facing(entity:facing())
        spell:set_hit_props(hit_props)
        spell:set_tile_highlight(Highlight.Flash)

        local time = 0

        spell.on_update_func = function()
            time = time + 1

            if time < 9 then
                return
            end

            spell.on_update_func = nil
            spell:set_tile_highlight(Highlight.None)
            spell:attack_tile()

            Resources.play_audio(SHOT_SFX)

            spell:set_texture(SHOT_TEXTURE)
            spell:sprite():set_layer(-3)

            local animation = spell:animation()
            animation:load(SHOT_ANIMATION)
            animation:set_state("DEFAULT")

            animation:on_complete(function()
                spell:delete()
            end)
        end

        Field.spawn(spell, tile)
    end

    navi = Artifact.new(user:team())

    action.on_execute_func = function()
        previously_visible = user:sprite():visible()

        local spawn_tile = user:current_tile()

        navi:set_height(63)
        navi:hide()

        navi:set_facing(user:facing())
        navi:sprite():set_texture(NAVI_TEXTURE)
        navi_animation = navi:animation()
        navi_animation:load(NAVI_ANIM_PATH)
        navi_animation:set_state("CHARACTER_IDLE")

        navi:set_shadow(SHADOW_TEXTURE)

        local cape = navi:create_sync_node()
        cape:sprite():set_texture(CAPE_TEXTURE)
        cape:sprite():use_parent_shader()
        cape:animation():load(CAPE_ANIM_PATH)
        cape:animation():set_state("CHARACTER_IDLE")

        local hit_tiles = {}

        local goal = 30
        local proceed = false
        local elevate = false
        local elevation = 0

        action.on_update_func = function()
            if navi == nil then return end
            if not navi:sprite():visible() then return end
            if elevate == false then return end
            if elevation >= goal then
                proceed = true
                elevate = false
                return
            end

            elevation = elevation + 1
            navi:set_elevation(elevation)
        end

        ChipNaviLib.swap_in(navi, user, function()
            Resources.play_audio(APPEAR_SFX)
            navi_animation:set_state("CHARACTER_IDLE")
            navi_animation:set_playback(Playback.Loop)

            navi_animation:on_complete(function()
                if proceed == false then
                    if elevate == false then elevate = true end
                    return
                end

                cape:sprite():set_layer(4)

                navi_animation:set_state("BUSTER_SHOOTING_START")
                navi_animation:on_complete(function()
                    navi_animation:set_state("BUSTER_SHOOTING")
                    navi_animation:set_playback(Playback.Loop)

                    local end_action = false
                    local last_tile

                    navi_animation:on_frame(1, function()
                        if end_action == true then
                            cape:sprite():set_layer(-4)
                            navi_animation:set_state("CHARACTER_IDLE")
                            navi_animation:on_complete(function()
                                ChipNaviLib.swap_in(user, navi, function()
                                    action:end_action()
                                end)
                            end)
                            return
                        end

                        for i = 1, 3, 1 do
                            -- resolve range for tiles
                            local min_x
                            local max_x

                            Field.find_characters(function(c)
                                if c:team() == user:team() then
                                    return c:team() ~= Team.Other
                                end

                                local x = c:current_tile():x()

                                if not min_x then
                                    min_x = x - 2
                                    max_x = x + 2
                                else
                                    min_x = math.min(min_x, x - 2)
                                    max_x = math.max(max_x, x + 2)
                                end

                                return false
                            end)

                            -- find target tiles
                            local x = navi:current_tile():x()
                            local facing = navi:facing()
                            local tiles = Field.find_tiles(function(tile)
                                if tile:is_edge() or tile == last_tile then return false end
                                if tile:team() == navi:team() and tile:team() ~= Team.Other then return false end
                                if hit_tiles[tile] ~= nil and hit_tiles[tile] == 8 then return false end

                                local tile_x = tile:x()

                                if min_x and (tile_x < min_x or tile_x > max_x) then return false end

                                if facing == Direction.Left then return tile_x < x end

                                return tile_x > x
                            end)

                            -- attack a tile
                            if #tiles == 0 then
                                end_action = true
                                return
                            end

                            last_tile = tiles[math.random(#tiles)]
                            spawn_shot_spell(navi, last_tile)

                            if hit_tiles[last_tile] == nil then
                                hit_tiles[last_tile] = 1
                            else
                                hit_tiles[last_tile] = hit_tiles[last_tile] + 1
                            end

                            -- spawn sparks
                            local x_offset = math.random(-8, 8)
                            local y_offset = math.random(-16, 16) - navi:height() // 2

                            if facing == Direction.Left then
                                x_offset = x_offset - 8
                            else
                                x_offset = x_offset + 8
                            end

                            local spark = bn_assets.HitParticle.new("SPARK_1", x_offset, y_offset)

                            spark:set_elevation(elevation)

                            Field.spawn(spark, navi:current_tile())
                        end
                    end)
                end)
            end)
        end)

        Field.spawn(navi, spawn_tile)
    end

    action.on_action_end_func = function()
        if previously_visible ~= nil then
            user:sprite():set_visible(previously_visible)
        end

        if navi and not navi:deleted() then
            navi:erase()
        end
    end

    return action
end
