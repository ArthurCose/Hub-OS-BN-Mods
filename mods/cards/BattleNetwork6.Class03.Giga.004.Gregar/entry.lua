local bn_assets = require("BattleNetwork.Assets")

local soldier_texture = bn_assets.load_texture("colonel_soldier.png")
local soldier_anim_path = bn_assets.fetch_animation_path("colonel_soldier.animation")

local gun_sound = bn_assets.load_audio("gunner_shot.ogg")

local function create_soldier_shot(team, hit_props, facing)
    local spell = Spell.new(team)
    spell:set_facing(facing)
    spell:set_hit_props(hit_props)

    spell.on_update_func = function()
        spell:attack_tile()

        if spell:is_moving() then
            return
        end

        local dest = spell:get_tile(spell:facing(), 1)

        if not dest then
            spell:delete()
            return
        end

        spell:slide(dest, 1)
    end

    spell.on_collision_func = function()
        local next_tile = spell:get_tile(spell:facing(), 1)

        if next_tile then
            next_tile:attack_entities(spell)
        end

        spell:delete()
    end

    Resources.play_audio(gun_sound)

    return spell
end

local function spawn_soldier(team, facing, hit_props, tile)
    local soldier = Spell.new(team)

    soldier:set_facing(facing)
    soldier:set_texture(soldier_texture)

    local anim = soldier:animation()
    anim:load(soldier_anim_path)
    anim:set_state("SPAWN")

    anim:on_complete(function()
        anim:set_state("ATTACK")

        for i = 3, 9, 3 do
            anim:on_frame(i, function()
                Field.spawn(create_soldier_shot(team, hit_props, facing), tile:get_tile(soldier:facing(), 1))
            end)
        end

        anim:on_complete(function()
            anim:set_state("REMOVE")
            anim:on_complete(function()
                soldier:erase()
            end)
        end)
    end)

    Field.spawn(soldier, tile)
end

function card_init(user, props)
    local action = Action.new(user, "CHARACTER_IDLE")
    action:set_lockout(ActionLockout.new_sequence())

    action.on_execute_func = function()
        local team = user:team()
        local facing = Direction.Right
        local hit_props = HitProps.from_card(props, user:context())

        local start_x = Field.width() - 2
        local increment = -1

        if team == Team.Blue then
            facing = Direction.Left
            start_x = 1
            increment = 1
        end

        local function create_soldier_wave(list)
            local delay = 9
            local spawn = 1
            local spawned_something = false

            local soldier_handler = user:create_component(Lifetime.ActiveBattle)

            soldier_handler.on_update_func = function()
                if delay % 9 == 0 then
                    while not spawned_something do
                        if list[spawn] then
                            spawn_soldier(team, facing, hit_props, list[spawn])
                            spawned_something = true
                        end

                        spawn = spawn + 1

                        if spawn == Field.height() - 1 then
                            spawned_something = true
                            soldier_handler:eject()
                        end
                    end
                end

                spawned_something = false

                delay = delay + 1
            end
        end

        local occupied_query = function()
            return true
        end

        local function tile_checker()
            local success_count = 0
            local max_y = Field.height() - 2
            local tile_array = {}

            -- Loop until we can spawn a soldier
            while success_count == 0 do
                -- Collect column
                for y = 1, max_y do
                    tile_array[y] = Field.tile_at(start_x, y)
                end

                -- Check which ones can't have a spawn
                -- Probably redundant
                for i = 1, max_y do
                    if tile_array[i]:is_edge() then
                        -- Can't spawn soldiers on edge tiles, completely fail
                        return nil
                    end

                    if not tile_array[i]:is_walkable() or tile_array[i]:team() ~= team or #tile_array[i]:find_obstacles(occupied_query) > 0 then
                        tile_array[i] = nil
                    else
                        success_count = success_count + 1
                    end
                end

                -- Try the next col
                start_x = start_x + increment
            end

            return tile_array
        end

        local colforce_handler = user:create_component(Lifetime.ActiveBattle)
        local delay = 5

        colforce_handler.on_update_func = function()
            if delay % 50 == 0 then
                local tile_array = tile_checker()

                if not tile_array then
                    colforce_handler:eject()
                    return
                end

                create_soldier_wave(tile_array)
            end

            delay = delay - 1
        end
    end

    return action
end
