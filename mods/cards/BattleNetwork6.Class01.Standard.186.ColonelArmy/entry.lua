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
    local soldier = Obstacle.new(team)

    soldier:set_facing(facing)
    soldier:set_texture(soldier_texture)
	soldier:enable_sharing_tile(false)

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

        if team == Team.Blue then
            facing = Direction.Left
        end

		Field.find_obstacles(function(obs)
			if Obstacle.from(obs) then
                local tile = obs:current_tile()
                
				spawn_soldier(team, facing, hit_props, tile)
                obs:delete()
			end
		end)
    end

    return action
end
