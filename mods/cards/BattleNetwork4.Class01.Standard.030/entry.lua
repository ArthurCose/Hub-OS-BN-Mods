---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local AUDIO = bn_assets.load_audio("WoodBreath.ogg")
local TEXTURE = bn_assets.load_texture("bn4_elem_breath_attacks.png")
local SPELL_ANIM = bn_assets.fetch_animation_path("bn4_elem_breath_attacks.animation")
local BUSTER_TEXTURE = bn_assets.load_texture("bn4_breath_buster.png")
local BUSTER_ANIM = bn_assets.fetch_animation_path("bn4_breath_buster.animation")

local frame_times = { { 1, 42 } }

function card_init(actor, props)
    local action = Action.new(actor, "CHARACTER_SHOOT")
    action:override_animation_frames(frame_times)
    action:set_lockout(ActionLockout.new_animation())
    action.on_execute_func = function(self, user)
        user:set_counterable(true)
        local buster = self:create_attachment("BUSTER")
        buster:sprite():set_texture(BUSTER_TEXTURE)
        buster:sprite():set_layer(-1)
        buster:sprite():use_root_shader()
        local buster_anim = buster:animation()
        buster_anim:load(BUSTER_ANIM)
        buster_anim:set_state("SPAWN_WOOD")

        local tile = user:get_tile(user:facing(), 2)

        local attackTileIndex = 0
        buster_anim:on_frame(3, function()
            buster_anim:set_state("ATTACK_WOOD")
            buster_anim:set_playback(Playback.Loop)
            user:set_counterable(false)
            local spawn_step = action:create_step()
            local next_spawn = 0
            spawn_step.on_update_func = function()
                if next_spawn > 0 then
                    next_spawn = next_spawn - 1
                    return
                end
                next_spawn = 14

                if attackTileIndex == 0 then
                    create_attack(user, props, user:get_tile(user:facing(), 1))
                end

                if attackTileIndex == 1 then
                    create_attack(user, props, tile, true)
                    create_attack(user, props, tile:get_tile(Direction.Up, 1))
                    create_attack(user, props, tile:get_tile(Direction.Down, 1))
                end

                attackTileIndex = attackTileIndex + 1

                local wait_step = action:create_step()
                local wait_time = 0
                wait_step.on_update_func = function()
                    wait_time = wait_time + 1

                    if wait_time > 10 then
                        wait_step:complete_step()
                    end
                end
            end
        end)
    end
    local aud = 0

    action.on_update_func = function()
        aud = aud + 1
        if aud % 7 == 0 then Resources.play_audio(AUDIO) end
    end
    return action
end

function create_attack(user, props, spawn_tile)
    if not spawn_tile or not spawn_tile:is_walkable() then return end

    local spell = Spell.new(user:team())
    local hitter = false
    spell:set_facing(user:facing())
    spell:set_texture(TEXTURE)

    local anim = spell:animation()
    anim:load(SPELL_ANIM)
    anim:set_state("SPAWN_WOOD")
    anim:on_complete(function()
        anim:set_state("LOOP_WOOD")
        anim:on_complete(function()
            anim:set_state("DESPAWN_WOOD")
            anim:on_complete(function()
                spell:delete()
                spell:current_tile():set_state(TileState.Grass)
            end)
        end)
    end)

    local hit_props = HitProps.from_card(
        props,
        user:context(),
        Drag.None
    )

    spell:set_hit_props(hit_props)

    spell.on_update_func = function(self)
        if spell:current_tile():is_edge() then self:delete() end
        self:attack_tile()
    end

    spell.on_delete_func = function(self) self:erase() end

    -- spawn the fire
    Field.spawn(spell, spawn_tile)
end
