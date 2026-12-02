local bn_assets = require("BattleNetwork.Assets")

local shell_texture = Resources.load_texture("armadill.png")

local shell_animation_path = _folder_path .. ("armadill.animation")

local shell_sfx = bn_assets.load_audio("charge_cross_tackle.ogg")

local FRAME1 = { 1, 6 }
local FRAME2 = { 2, 2 }
local FRAME3 = { 3, 2 }
local FRAME4 = { 4, 18 }
local FRAMES = { FRAME1, FRAME2, FRAME3, FRAME4 }

---@param user Entity
---@param props CardProperties
function card_init(user, props)
    local action = Action.new(user, "CHARACTER_SWING_HAND")
    action:override_animation_frames(FRAMES)
    action:set_lockout(ActionLockout.new_animation())

    ---@param spawn_tile Tile
    local function create_attack(spawn_tile)
        if spawn_tile:is_edge() then return end
        local team = user:team()
        local facing = user:facing()

        local spell = Spell.new(team)
        spell:set_facing(facing)
        spell:set_hit_props(
            HitProps.from_card(props, user:context())
        )

        spell:set_tile_highlight(Highlight.Solid)

        local sprite = spell:sprite()
        sprite:set_texture(shell_texture)

        local animation = spell:animation()
        animation:load(shell_animation_path)
        animation:set_state("IRON_SHELL")
        animation:set_playback(Playback.Loop)
        animation:apply(sprite)

        local slide_timer = 6
        local direction = facing
        local stop = 12


        spell.on_update_func = function(self)
            local tile = self:current_tile()

            if not tile then
                self:erase()
            end

            if not tile:is_edge() and not tile:is_walkable() then
                self:delete()
                return
            end

            if stop == 12 or stop == 6 then
                self:attack_tile()
            end

            if not self:is_moving() then
                local destination_tile = self:get_tile(direction, 1)
                if destination_tile and destination_tile:is_edge() and stop > 0 then
                    stop = stop - 1
                    return
                end

                self:slide(destination_tile, slide_timer)
            end
        end

        Field.spawn(spell, spawn_tile)
    end

    action.on_execute_func = function(self, user)
        user:set_counterable(true)

        self:on_anim_frame(2, function()
            local tile = user:get_tile(user:facing(), 1)
            if tile then create_attack(tile) end
            Resources.play_audio(shell_sfx)
        end)

        self:on_anim_frame(3, function()
            user:set_counterable(false)
        end)
    end

    action.on_action_end_func = function()
        user:set_counterable(false)
    end

    return action
end
