local bn_assets = require("BattleNetwork.Assets")

local DICE_BOMB_TEXTURE = Resources.load_texture("dice_bomb.png")
local DICE_BOMB_ANIM_PATH = "dice_bomb.animation"

local LAND_SFX = bn_assets.load_audio("physical_object_land.ogg")
local EXPLOSION_SFX = bn_assets.load_audio("explosion_defeatedmob.ogg")

---@type BombLib
local BombLib = require("dev.konstinople.library.bomb")

local dice_bomb = BombLib.new_bomb()
dice_bomb:set_bomb_texture(DICE_BOMB_TEXTURE)
dice_bomb:set_bomb_animation_path(_folder_path .. DICE_BOMB_ANIM_PATH)
dice_bomb:set_bomb_held_animation_state("HIDDEN")
dice_bomb:set_bomb_animation_state("SPIN")
dice_bomb:set_bomb_shadow(Shadow.Small)
dice_bomb:set_execute_sfx(bn_assets.load_audio("lob_bomb.ogg"))


---@param soul_manager BattleNetwork4.Player.MegaMan._SoulManager
return function(soul_manager)
  local player = soul_manager:owner()

  soul_manager:create_form({
    element = Element.None,
    required_element = Element.Plus,
    folder_path = _folder_path,

    overlay_texture = "idle_overlay.png",
    overlay_anim_path = "idle_overlay.animation",

    on_activate_func = function()
      player:boost_augment("BattleNetwork6.Program15.NumberOpen", 1)

      local damage_plus_ten = AuxProp.new()
          :increase_card_damage(10)
      player:add_aux_prop(damage_plus_ten)

      return function()
        player:boost_augment("BattleNetwork6.Program15.NumberOpen", -1)
        player:remove_aux_prop(damage_plus_ten)
      end
    end,

    charged_attack_func = function()
      -- use player before the callback, because they may be deleted by the time the bomb lands
      local team = player:team()
      local facing = player:facing()
      local context = player:context()

      return dice_bomb:create_action(player, function(tile)
        if not tile or not tile:is_walkable() then return end

        local physical_bomb = Spell.new(team)
        local bomb_sprite = physical_bomb:sprite()
        bomb_sprite:set_texture(DICE_BOMB_TEXTURE)
        bomb_sprite:set_layer(-1)

        local bomb_anim = physical_bomb:animation()
        bomb_anim:load(DICE_BOMB_ANIM_PATH)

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
            10,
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
              result * 10,
              Hit.Flinch | Hit.Flash,
              Element.None,
              Element.None,
              context,
              Drag.None
            )
          )

          bomb_anim:set_state("BOUNCE")

          bomb_anim:on_frame(1, function()
            Resources.play_audio(LAND_SFX)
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

            Resources.play_audio(EXPLOSION_SFX)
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
    end,
  })
end
