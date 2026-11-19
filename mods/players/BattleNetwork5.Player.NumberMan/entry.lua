---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BombLib
local BombLib = require("dev.konstinople.library.bomb")

local bomb = BombLib.new_bomb()
local dice_bomb_texture = Resources.load_texture("dice_bomb.png")
bomb:set_bomb_texture(dice_bomb_texture)
bomb:set_bomb_animation_path(_folder_path .. "dice_bomb.animation")
bomb:set_bomb_held_animation_state("HIDDEN")
bomb:set_bomb_animation_state("SPIN")
bomb:set_bomb_shadow(Shadow.Small)
bomb:set_execute_sfx(bn_assets.load_audio("lob_bomb.ogg"))

local land_audio = Resources.load_audio("dice_land.ogg")
local magnum_explode = bn_assets.load_audio("magnum_explode.ogg")

---@param player Entity
function player_init(player)
  player:set_height(50.0)
  player:load_animation("battle.animation")
  player:set_texture(Resources.load_texture("battle.png"))
  player:boost_augment("BattleNetwork6.Program15.NumberOpen", 1)

  player:set_charge_position(2, -28)

  EmotionsLib.implement_supported_full(player)

  -- chip boost
  player:add_aux_prop(
    AuxProp.new()
    :require_card_primary_element(Element.None)
    :increase_card_damage(10)
  )


  player.normal_attack_func = function(self)
    return Buster.new(self, false, player:attack_level())
  end

  local charge_timing = { 90, 80, 70, 65, 60 }
  player.calculate_charge_time_func = function()
    return charge_timing[player:charge_level()] or charge_timing[#charge_timing]
  end

  player.charged_attack_func = function(self)
    -- use player before the callback, because they may be deleted by the time the bomb lands
    local team = player:team()
    local facing = player:facing()
    local context = player:context()

    return bomb:create_action(player, function(tile)
        if not tile or not tile:is_walkable() then return end

        local physical_bomb = Spell.new(team)
        local bomb_sprite = physical_bomb:sprite()
        bomb_sprite:set_texture(dice_bomb_texture)
        bomb_sprite:set_layer(-1)

        local bomb_anim = physical_bomb:animation()
        bomb_anim:load("dice_bomb.animation")

        local tiles = {}
        local tile_x = tile:x()
        local tile_y = tile:y()

        for x = -1, 1, 1 do
            for y = -1, 1, 1 do
                local prospective_tile = Field.tile_at(tile_x + x, tile_y + y)
                if not prospective_tile or prospective_tile:is_edge() then goto continue end
                table.insert(tiles, prospective_tile)
                ::continue::
            end
        end

        local spell = Spell.new(team)
        spell:set_facing(facing)
        spell:set_hit_props(
            HitProps.new(
                (10 * math.min(player:attack_level(), 5)),
                Hit.Flinch | Hit.Flash,
                Element.None,
                Element.None,
                context,
                Drag.None
            )
        )

        physical_bomb:set_shadow(Shadow.Small)

        local spawn_explosions = false
        local bomb_flashes = false
        local flash_timer = 30
        local bomb_can_attack = false

        physical_bomb.on_spawn_func = function()
            local result = math.random(1, 6)

            physical_bomb:set_hit_props(
                HitProps.new(
                    (15 + (5 * math.min(player:attack_level(), 5))) * result,
                    Hit.Flinch | Hit.Flash,
                    Element.None,
                    Element.None,
                    context,
                    Drag.None
                )
            )

            bomb_anim:set_state("BOUNCE")

            bomb_anim:on_frame(1, function()
                Resources.play_audio(land_audio)
            end)

            bomb_anim:set_playback(Playback.Once)
            bomb_anim:on_complete(function()
                bomb_anim:set_state("RESULT_" .. tostring(result))
                bomb_flashes = true
                bomb_anim:set_playback(Playback.Loop)
            end)
        end

        physical_bomb.on_update_func = function(self)
            if bomb_flashes == true then
                if flash_timer > 0 then
                    flash_timer = flash_timer - 1
                    return
                end

                bomb_can_attack = true
                spawn_explosions = true
                bomb_flashes = false
                return
            end


            if bomb_can_attack ~= true then return end

            if spawn_explosions == true then
                local i = 1;

                while i <= #tiles do
                    local explosion = Explosion.new()
                    -- no sound
                    explosion.on_spawn_func = nil
                    Field.spawn(Explosion.new(), tiles[i])
                    self:attack_tile(tiles[i])
                    i = i + 1
                end

                Resources.play_audio(magnum_explode)
                spawn_explosions = false
                tiles = {}
            end

            self:erase()
        end

        spell.on_update_func = function(self)
            if #tile:find_entities(function(ent)
                    return ent:hittable()
                end) > 0 then
                self:attack_tile()
            else
                Field.spawn(physical_bomb, tile)
            end

            self:erase()
        end

        Field.spawn(spell, tile)
    end)
  end

end
