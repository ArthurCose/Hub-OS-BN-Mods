---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

---@type BombLib
local BombLib = require("dev.konstinople.library.bomb")

local bomb_texture = bn_assets.load_texture("black_bomb.png")
local bomb_anim_path = bn_assets.fetch_animation_path("black_bomb.animation")

local shadow = bn_assets.load_texture("bn6_kunai_shadow.png")

local landing_sfx = bn_assets.load_audio("golmhit_low.ogg")
local explosion_sfx = bn_assets.load_audio("explosion_blackbomb.ogg")

local bomb = BombLib.new_bomb()
bomb:set_bomb_texture(bn_assets.load_texture("bomb.png"))
bomb:set_bomb_animation_path(bn_assets.fetch_animation_path("bomb.animation"))
bomb:set_bomb_shadow(shadow)
bomb:set_execute_sfx(bn_assets.load_audio("lob_bomb.ogg"))
bomb:set_air_duration(52)

bomb.swap_bomb_func = function(action)
    local user = action:owner()
    local props = action:copy_card_properties()

    local check_tile = user:get_tile(user:facing(), 3)
    local check_team

    if check_tile and check_tile:is_walkable() then check_team = check_tile:team() end

    local hit_props = HitProps.from_card(props, user:context())

    hit_props.context.aggressor = nil

    local black_bomb = Obstacle.new(Team.Other)
    black_bomb:set_height(30)
    black_bomb:set_health(100)
    black_bomb:set_owner(user)
    black_bomb:enable_hitbox(false)

    black_bomb:add_aux_prop(AuxProp.new():declare_immunity(~Hit.None))

    local tiles = Field.find_tiles(function(tile)
        if tile:is_edge() then return false end
        if check_team == nil then return true end
        return tile:team() == check_team or tile:team() == Team.Other
    end)

    local index = 1
    local audio_played = false
    local update_component = false
    local explosion_handler = user:create_component(Lifetime.ActiveBattle)

    local function create_explosion_and_visual(tile)
        local spell = Spell.new(Team.Other)

        -- Use TimeBomb's hit props
        spell:set_hit_props(hit_props)

        spell.on_update_func = function(self)
            self:attack_tile()
            self:delete()
        end

        local explosion = Explosion.new()
        explosion.on_spawn_func = nil

        Field.spawn(spell, tile)
        Field.spawn(explosion, tile)
    end

    explosion_handler.on_update_func = function(self)
        if update_component == false then return end

        if index == 1 then
            Resources.play_audio(explosion_sfx)
        end

        if index > #tiles then
            self:eject()
            return
        end

        create_explosion_and_visual(tiles[index])

        index = index + 1
    end

    -- instantly delete when hit with a Break hit
    local break_defense = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
    break_defense.defense_func = function(defense, _, defender, hit_props)
        local break_hit = hit_props.element == Element.Break
            or hit_props.secondary_element == Element.Break
            or hit_props.flags & Hit.PierceGuard ~= 0

        local fire_hit = hit_props.element == Element.Fire
            or hit_props.secondary_element == Element.Fire

        if break_hit or fire_hit then defender:delete() end
        if fire_hit then
            update_component = true
        end
    end

    black_bomb:add_defense_rule(break_defense)

    black_bomb:set_texture(bomb_texture)

    local bomb_anim = black_bomb:animation()
    bomb_anim:load(bomb_anim_path)
    bomb_anim:set_state("DEFAULT")

    black_bomb:set_facing(user:facing())
    black_bomb:set_shadow(shadow)

    local timer = 6000

    black_bomb.on_update_func = function(self)
        local elevation = black_bomb:elevation()

        if elevation < 16 and elevation > 0 then
            black_bomb:attack_tile()
            black_bomb:enable_hitbox()
        end

        if elevation > 0 then
            return
        end

        if not self:current_tile():is_walkable() then
            self:delete()
            return
        end

        if audio_played == false then
            Field.shake(8, 20)
            audio_played = true
            Resources.play_audio(landing_sfx)
        end


        -- Don't count down if already set to erase
        if self:will_erase_eof() then return end

        -- Don't count down during time freeze
        if TurnGauge.frozen() then return end

        if timer == 0 then
            self:delete()
            return
        end

        timer = timer - 1
    end

    black_bomb.on_collision_func = function(self, other)
        local is_fire = other:element() == Element.Fire

        if is_fire then
            update_component = true
        else
            hit_props.damage = 100
        end

        other:hit(hit_props)

        -- collided with something, delete
        black_bomb:delete()
    end

    black_bomb.on_delete_func = function(self)
        self:erase()
    end

    return black_bomb
end

---@param user Entity
function card_init(user, props)
    return bomb:create_action(user, function(main_tile, black_bomb)
        if not main_tile or not main_tile:is_walkable() then return end

        black_bomb:enable_hitbox(true)
    end)
end
