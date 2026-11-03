local bn_assets = require("BattleNetwork.Assets")
local critical_audio = bn_assets.load_audio("deltaray_beep.ogg")

local function handle_head_drive(augment, owner, level)
    local wait = 20
    local start_component = owner:create_component(Lifetime.Scene)
    local entity = Artifact.new()
    local working_value = owner:recall("SUMMON_LEVEL_BOOST")
    if working_value == nil then working_value = 0 end
    owner:remember("SUMMON_LEVEL_BOOST", math.max(0, working_value - level))

    entity.on_spawn_func = function()
        owner:remember("SUMMON_LEVEL_BOOST", working_value + level)
    end

    start_component.on_update_func = function(self)
        wait = wait - 1
        if wait > 0 then return end

        local tile = Field.tile_at(Field.height(), Field.width() / 2)

        -- make sure spawntile for the tracking entity exists
        if tile then Field.spawn(entity, tile) end

        self:eject()
    end
end

local function handle_body_drive(augment, owner, level)
    augment.calculate_card_charge_time_func = function(self, props)
        local result = nil
        if props.recover == 0 or props.time_freeze == true or props.card_class ~= CardClass.Standard then return result end
        return 70
    end

    augment.charged_card_func = function(self, props)
        local recover = props.recover + (25 * level)
        local target_list = Field.find_characters(function(character)
            return character:team() == owner:team()
        end)
        for i = 1, #target_list, 1 do
            local recov = bn_assets.Recovery.new(target_list[i], math.floor(recover / #target_list))
            Field.spawn(recov, target_list[i]:current_tile())
        end

        props.recover = math.min(props.recover, 50)
        return Action.from_card(owner, props)
    end
end

local function handle_arm_drive(augment, owner, level)

end

local function handle_leg_drive(augment, owner, level)
    local team = owner:team()

    local cooldown = 0
    local max_cooldown = 30 - (level * 5)
    local cooldown_manager = owner:create_component(Lifetime.ActiveBattle)
    cooldown_manager.on_update_func = function()
        if cooldown == 0 then return end
        cooldown = cooldown - 1
    end

    local function is_swap_valid(swap_target)
        local result = true
        local target_owner = swap_target:owner()
        if level == 1 then
            if Player.from(swap_target) ~= nil or target_owner ~= owner then result = false end
        elseif level == 2 then
            if Player.from(swap_target) ~= nil or (target_owner ~= owner and target_owner ~= team) then result = false end
        end

        if swap_target:team() ~= team and swap_target:team() ~= Team.Other then result = false end

        return result
    end

    local function perform_default_move(start_tile, vector)
        local next_tile = Field.tile_at(start_tile:x() + vector.x, start_tile:y() + vector.y)

        if not next_tile then return end
        if not owner:can_move_to(next_tile) then return end

        owner:queue_default_player_movement(next_tile)
    end

    augment.movement_func = function(self, direction)
        if owner:is_moving() then return end
        if owner:is_dragged() then return end
        if owner:is_immobile() then return end

        local vector = Direction.vector(direction)
        local start_tile = owner:current_tile()

        if vector.y ~= 0 then vector.x = 0 end

        if cooldown > 0 then
            perform_default_move(start_tile, vector)
            return
        end

        local swap_target = nil
        local next_tile = Field.tile_at(start_tile:x() + vector.x, start_tile:y() + vector.y)

        -- No edge tiles.
        if next_tile:is_edge()
            -- Must be same team, or Team.Other
            or (next_tile:team() ~= Team.Other and not owner:is_team(next_tile:team()))
        then
            return
        end

        local list = next_tile:find_characters(function(character) return character:team() == team end)

        -- No targets, no need.
        if list == nil or #list == 0 then
            perform_default_move(start_tile, vector)
            return
        end

        -- Two targets? We won't swap them both, so we can't.
        if #list > 1 then return end

        -- Invalid for swapping? Nope, no can do.
        if not is_swap_valid(list[1]) then return end

        -- We have to be able to move to it.
        if not owner:ignoring_hole_tiles() and not next_tile:is_walkable() then return end

        swap_target = list[1]

        -- Remove reservation for the swap target on their current tile so we can move there.
        next_tile:remove_reservation_for(swap_target)

        -- Begin sliding quickly.
        owner:slide(next_tile, 4, function()
            -- Remove reservation on our old tile once we start sliding, so the target can move there.
            start_tile:remove_reservation_for(owner)

            -- Slide the swap target to your old tile once you start sliding.
            swap_target:slide(start_tile, 4)

            cooldown = max_cooldown
        end)
    end
end

function augment_init(augment)
    local function includes(table, value)
        for _, v in ipairs(table) do
            if value == v then
                return true
            end
        end

        return false
    end

    local owner = augment:owner()
    local set_count = 0

    local wait_component = owner:create_component(Lifetime.Scene)

    wait_component.on_init_func = function()
        local head = owner:get_augment("dev.GladeWoodsgrove.SwitchDrives.SummonerCowl")
        local body = owner:get_augment("dev.GladeWoodsgrove.SwitchDrives.SummonerRobes")
        local arms = owner:get_augment("dev.GladeWoodsgrove.SwitchDrives.SummonerGlyphs")
        local legs = owner:get_augment("dev.GladeWoodsgrove.SwitchDrives.SummonerMount")

        local list = { head, body, arms, legs }

        for i = 1, #list, 1 do
            if list[i] ~= nil then set_count = set_count + 1 end
        end

        if head ~= nil then
            handle_head_drive(augment, owner, set_count)
        end

        if body ~= nil then
            handle_body_drive(augment, owner, set_count)
        end

        if arms ~= nil then
            handle_arm_drive(augment, owner, set_count)
        end

        if legs ~= nil then
            handle_leg_drive(augment, owner, set_count)
        end

        local increase_value = 0.05 * set_count

        local fragile_summoner = AuxProp.new()
            :require_hit_damage(Compare.GT, 0)
            :increase_hit_damage("DAMAGE * " .. tostring(increase_value))

        owner:add_aux_prop(fragile_summoner)

        local boost = 0.1 * set_count

        local function create_bonuses(target, props, component)
            if target == nil then return end

            local defense = AuxProp.new()
                :require_hit_damage(Compare.GT, 0)
                :decrease_hit_damage("clamp(DAMAGE, 1, DAMAGE * " .. tostring(boost) .. ")")

            target:add_aux_prop(defense)

            if set_count >= 4 then
                local update_health = target:create_component(Lifetime.Scene)
                update_health.on_update_func = function(self)
                    if target:spawned() == false then return end

                    local health = target:health()
                    local bonus = math.ceil(health * 0.2)

                    target:set_health(health + bonus)

                    self:eject()
                end
            end

            local boosted_spells = {}
            local offense_component = target:create_component(Lifetime.ActiveBattle)
            offense_component.on_update_func = function(self)
                if target:deleted() or target:will_erase_eof() then
                    self:eject()
                    return
                end

                Field.find_spells(function(spell)
                    local spell_props = spell:copy_hit_props()

                    if spell_props == nil then return false end

                    local context = spell_props.context

                    if context.aggressor ~= target:id() or spell_props.damage <= 0 then return false end

                    for i = #boosted_spells, 1, -1 do
                        local boosted = boosted_spells[i]
                        local boosted_spell = Field.get_entity(boosted)
                        if boosted_spell == nil then
                            boosted_spells[i] = boosted_spells[#boosted_spells]
                            boosted_spells[#boosted_spells] = nil
                        end
                    end

                    if includes(boosted_spells, spell:id()) == true then
                        return false
                    end

                    local attack_level = 0

                    if not owner:deleted() then attack_level = math.min(5, owner:attack_level()) end

                    local attack_boost = 0.08 * math.max(attack_level, set_count)

                    spell_props.damage = spell_props.damage + (spell_props.damage * attack_boost)

                    local crit_chance = 2.5
                    if owner:deleted() then
                        crit_chance = crit_chance * set_count
                    else
                        crit_chance = math.ceil(owner:charge_level() * 2.5)
                    end

                    if math.random(1, 100) <= crit_chance then
                        Resources.play_audio(critical_audio)

                        local crit_damage = 0.05
                        if owner:deleted() then
                            crit_damage = crit_damage * set_count
                        else
                            crit_damage = 0.05 * owner:charge_level()
                        end
                        spell_props.damage = spell_props.damage + (spell_props.damage * crit_damage)
                    end

                    spell:set_hit_props(spell_props)

                    table.insert(boosted_spells, spell:id())

                    return true
                end)
            end

            local duration_checker = target:create_component(Lifetime.ActiveBattle)
            local reduction_amount = 0.04
            if owner:deleted() then
                reduction_amount = reduction_amount * set_count
            else
                reduction_amount = reduction_amount * owner:rapid_level()
            end

            local remaining_flags = props.hit_flags
            local count = 0
            local blockers = {}
            local reduced_statuses = {}

            while remaining_flags ~= 0 do
                if remaining_flags & 1 == 1 then
                    table.insert(blockers, 1 << (count))
                    count = count + 1
                end

                remaining_flags = remaining_flags >> 1
            end

            duration_checker.on_update_func = function(self)
                for s = 1, #blockers, 1 do
                    local status = blockers[s]
                    if Hit.mobility_blockers() | status ~= Hit.mobility_blockers() then goto continue end
                    local duration = self:owner():remaining_status_time(status)
                    if duration <= 0 then
                        if reduced_statuses[blockers[s]] == true then
                            reduced_statuses[blockers[s]] = false
                        end

                        goto continue
                    end

                    duration = duration * reduction_amount
                    self:owner():remove_status(status)
                    self:owner():apply_status(status, duration)
                    reduced_statuses[blockers[s]] = true

                    ::continue::
                end
            end

            component:eject()
        end

        local boosted_summons = AuxProp.new()
            :require_card_tag("VIRUS SUMMON")
            :require_card_tag_absent("BELLIGERENT SUMMON")
            :intercept_action(function(action)
                local old_list = Field.find_characters(function(character)
                    return character:team() == owner:team() and Player.from(character) == nil
                end)

                local boost_component = owner:create_component(Lifetime.Scene)
                local props = action:copy_card_properties()

                boost_component.on_update_func = function(self)
                    local new_list = Field.find_characters(function(character)
                        return character:team() == owner:team() and Player.from(character) == nil
                    end)

                    if #old_list == 0 then
                        create_bonuses(new_list[1], props, self)
                    else
                        for i = 1, #new_list, 1 do
                            for ii = 1, #old_list, 1 do
                                if new_list[i]:id() == old_list[ii]:id() then
                                    goto continue
                                end

                                create_bonuses(new_list[i], props, self)

                                ::continue::
                            end
                        end
                    end
                end
                return action
            end)

        owner:add_aux_prop(boosted_summons)
    end
end
