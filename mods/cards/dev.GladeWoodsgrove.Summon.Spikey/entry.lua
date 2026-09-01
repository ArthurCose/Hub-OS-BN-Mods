local SummonLib = require("dev.GladeWoodsgrove.library.Summon")
SummonLib:set_valid_ranks({ Rank.V1, Rank.V2, Rank.V3, Rank.SP })

function card_init(player, props)
    -- Owner: the entity (or team) that owns the summon. Affects limit.
    SummonLib:set_owner(player:team())

    -- Creates the summon and sets up some necessary data.
    SummonLib.new_summon(player, "BattleNetwork3.Character.Spikey")

    -- Enable current health drain to empower the summon.
    SummonLib:enable_health_transfer(true, false)

    local health_values = {
        { base = 100, max = 140 },
        { base = 120, max = 160 },
        { base = 130, max = 170 },
        { base = 140, max = 180 }
    }

    -- Set health transfer ratio.
    SummonLib:set_health_transfer_ratio(1, 1)

    -- Sets a table of values for base and maximum health relevant to rank.
    SummonLib:set_health_values_table(health_values)

    SummonLib:enable_ranked_summon(true)

    -- Creates an action which we can return to have a valid Chip.
    return SummonLib:create_summon_action()
end
