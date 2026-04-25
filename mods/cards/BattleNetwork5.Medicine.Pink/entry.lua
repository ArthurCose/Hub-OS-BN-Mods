local bn_helpers = require("BattleNetwork.Assets")

local TEXTURE = bn_helpers.load_texture("recover.png")
local ANIMATION = bn_helpers.fetch_animation_path("recover.animation")
local AUDIO = bn_helpers.load_audio("recover.ogg")

local function create_recov(user)
    local artifact = Artifact.new()
    artifact:set_texture(TEXTURE)
    artifact:set_facing(user:facing())
    artifact:sprite():set_layer(-1)

    local anim = artifact:animation()
    anim:load(ANIMATION)
    anim:set_state("DEFAULT")
    anim:on_complete(function()
        artifact:erase()
    end)

    Resources.play_audio(AUDIO)

    Field.spawn(artifact, user:current_tile())
end

local boosted_tag = "BattleNetwork5.Medicine.Pink boosted"
local has_component = {}

local function includes(list, value)
    for _, v in ipairs(list) do
        if v == value then
            return true
        end
    end

    return false
end

---@param player Entity
---@param index number
function card_mutate(player, index)
    local left_card = player:field_card(index - 1)

    if not left_card or left_card.damage == 0 or left_card.recover > 0 then
        return
    end

    local card = player:field_card(index)

    if not card then
        return
    end

    -- set recover value for AntiRecov and later reading
    left_card.recover = math.floor(player:max_health() / 10)

    if includes(card.tags, "LIMIT_RECOV") then
        left_card.recover = math.min(left_card.recover, 150)
    end

    -- tag for detection
    left_card.tags[#left_card.tags + 1] = boosted_tag
    player:set_field_card(index - 1, left_card)

    -- remove this card
    player:remove_field_card(index)

    if has_component[player:id()] then
        return
    end

    has_component[player:id()] = true

    -- detect tagged cards
    local detection_aux_prop = AuxProp.new()
        :require_card_tag(boosted_tag)
        :intercept_card(function(card_props)
            -- recover for the stored amount
            local aux_prop = AuxProp.new()
                :recover_health(card_props.recover)
                :with_callback(function()
                    create_recov(player)
                end)
                :once()
            player:add_aux_prop(aux_prop)

            return card_props
        end)

    player:add_aux_prop(detection_aux_prop)
end

function card_init()
    return nil
end
