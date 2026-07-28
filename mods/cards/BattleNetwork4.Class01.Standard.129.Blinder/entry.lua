local bn_assets = require("BattleNetwork.Assets")

local TEXTURE = bn_assets.load_texture("pixel.png")
local SFX = bn_assets.load_audio("blinder.ogg")

function card_init(user, props)
    local action = Action.new(user, "CHARACTER_IDLE")
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
        local edge_tile = Field.tile_at(0, Field.height() - 1)

        if not edge_tile then
            return
        end

        local sprite = user:sprite()
        local user_color = Color.new(255, 255, 255, 255)

        local node_spawn_artifact = Artifact.new()
        local node_spawn_artifact_sprite = node_spawn_artifact:sprite()
        node_spawn_artifact:set_facing(user:facing())
        node_spawn_artifact_sprite:set_layer(-999)
        Field.spawn(node_spawn_artifact, edge_tile)

        local flash_color = Resources.white_flash_color()
        local flash_size = math.max(Field.width(), Field.height()) * math.max(Tile:width(), Tile:height()) * 3

        local node = node_spawn_artifact_sprite:create_node()
        node:set_texture(TEXTURE)
        node:set_layer(-999)
        node:set_origin(0.5, 0.5)
        node:set_size(flash_size, flash_size)
        node:set_visible(false)
        node:set_color(flash_color)

        local timer = 0
        local flashes = 0

        Resources.play_audio(SFX, AudioBehavior.NoOverlap)

        local step = action:create_step()
        step.on_update_func = function()
            timer = timer + 1

            if timer >= 3 and flashes <= 5 then
                local visible = not node:visible()
                node:set_visible(visible)

                if not visible then
                    flashes = flashes + 1

                    -- an attempt to make this less harsh, fade out on every flash
                    flash_color.a = flash_color.a - 48
                    node:set_color(flash_color)
                end

                timer = 0
            end

            sprite:set_color(user_color)
            sprite:set_color_mode(ColorMode.Adopt)

            if flashes > 5 then
                local spell = Spell.new(user:team())
                local hitprops = HitProps.from_card(props)
                spell:set_hit_props(hitprops)

                local enemies = Field.find_characters(function(entity)
                    return not entity:is_team(user)
                end)

                for _, enemy in ipairs(enemies) do
                    spell:attack_tile(enemy:current_tile())
                end

                step:complete_step()
            end
        end

        sprite:set_color(user_color)
    end

    return action
end
