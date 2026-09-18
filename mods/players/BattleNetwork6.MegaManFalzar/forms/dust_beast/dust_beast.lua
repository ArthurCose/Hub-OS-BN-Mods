---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
local shared = require("../shared")
local beast_claw = require("../beast_base/beast_claw.lua")
local implement_trash_chute = require("../dust/trash_chute/trash_chute")

local VACUUM_TEXTURE = Resources.load_texture("vacuum.png")
local VACUUM_ANIMATION_PATH = _folder_path .. "vacuum.animation"
local VACUUM_SFX = bn_assets.load_audio("wind_burst.ogg")
local LAUNCH_SFX = bn_assets.load_audio("dust_launch.ogg")
local BUSTER_PEA_SHOT_SFX = bn_assets.load_audio("buster_pshot.ogg")


---@param player Entity
---@param form PlayerForm
---@param base_animation_path string
return function(player, form, base_animation_path, beast_table)
  shared.implement_form(player, form, {
      name = "dust_beast",
      is_beast = true,
      folder_path = _folder_path,
      base_animation_path = base_animation_path,
      element = Element.Break,
      charge_timing = { 80, 70, 60, 55, 50 }
    },
    beast_table)

  implement_trash_chute(player, form)

  local special_cooldown = 0

  form.on_update_func = function()
    if special_cooldown > 0 then
      special_cooldown = special_cooldown - 1
    end
  end

  ---@type Entity[]
  local inhaled = {}
  player:on_delete(function()
    for _, entity in ipairs(inhaled) do
      entity:erase()
    end
  end)

  form.normal_attack_func = function()
    if #inhaled == 0 then
      -- normal buster
      return Buster.new(player, false, player:attack_level())
    end

    -- shoot an inhaled obstacle
    local action = Action.new(player, "CHARACTER_SHOOT")
    action:override_animation_frames({ { 1, 1 }, { 2, 2 }, { 3, 2 }, { 4, 11 }, { 4, 19 } })

    action.on_execute_func = function()
      local buster = action:create_attachment("BUSTER")
      buster:sprite():set_texture(player:texture())
      local buster_anim = buster:animation()
      buster_anim:copy_from(player:animation())
      buster_anim:set_state("BUSTER")
    end

    action:on_anim_frame(2, function()
      Resources.play_audio(LAUNCH_SFX)
      Resources.play_audio(BUSTER_PEA_SHOT_SFX)

      local direction = player:facing()

      ---@type Entity
      local spell = table.remove(inhaled, 1)
      spell:set_tile_highlight(Highlight.Solid)
      spell:set_team(player:team())
      spell:set_hit_props(
        HitProps.new(
          200,
          Hit.Flinch | Hit.Flash | Hit.PierceGuard,
          Element.Break,
          player:context()
        )
      )

      local spell_sprite = spell:sprite()
      spell:set_offset(
        0,
        (spell_sprite:height() - spell_sprite:origin().y) // 2 - player:animation():get_point("BUSTER").y
      )

      spell.on_collision_func = function(_, other)
        shared.spawn_hit_artifact(
          other,
          "BREAK",
          math.random(-Tile:width() // 2, Tile:width() // 2),
          0
        )
        spell:delete()
      end

      spell.on_update_func = function()
        spell:attack_tile()

        if spell:is_moving() then
          return
        end

        local next_tile = spell:get_tile(direction, 1)

        if not next_tile then
          spell:delete()
          return
        end

        spell:slide(next_tile, 4)
      end

      local spawn_tile = player:get_tile(direction, 1)

      if spawn_tile then
        spawn_tile:add_entity(spell)
      else
        spell:delete()
      end
    end)

    return action
  end

  --form.charged_attack_func = function()
  --  return
  --end

  form.special_attack_func = function()
    if special_cooldown > 0 then
      local action = Action.new(player)
      action:set_lockout(ActionLockout.new_sequence())
      return action
    end
    special_cooldown = 30

    local action = Action.new(player, "SPECIAL_ATTACK")
    action.on_execute_func = function()
      local artifact = Artifact.new()
      artifact:set_facing(player:facing())
      artifact:set_texture(VACUUM_TEXTURE)

      local anim = artifact:animation()
      anim:load(VACUUM_ANIMATION_PATH)
      anim:set_state("DEFAULT")
      anim:on_complete(function()
        artifact:delete()
      end)

      Field.spawn(artifact, player:current_tile())
    end

    ---@type Entity[]
    local inhaling = {}

    action:on_anim_frame(4, function()
      Resources.play_audio(VACUUM_SFX)

      Field.find_obstacles(function(e)
        if not e:hittable() or not e:owner() or #inhaled + #inhaling >= 8 then
          return false
        end

        -- create a spell with the appearance of the entity
        local spell = Spell.new(player:team())

        spell.on_spawn_func = function()
          if e:deleted() then
            spell:delete()
            return
          end

          spell:set_facing(e:facing())
          spell:set_texture(e:texture())
          e:animation():apply(spell:sprite())

          if e:height() > 0 then
            spell:set_height(e:height())
          else
            spell:set_height(spell:sprite():origin().y)
          end

          inhaling[#inhaling + 1] = spell
          e:erase()
        end

        -- animate the vacuum
        -- we'll do math using global offsets
        -- then convert these offsets to a tiles and local offset
        local TILE_W, TILE_H = Tile:width(), Tile:height()
        local spawn_tile = e:current_tile()
        local start_x = spawn_tile:x() * TILE_W + TILE_W // 2
        local start_y = spawn_tile:y() * TILE_H + TILE_H // 2

        local time = 0
        local DURATION = 10

        spell.on_update_func = function()
          time = time + 1

          spell:current_tile():remove_entity(spell)

          if time > DURATION then
            spell.on_update_func = nil
            return
          end

          local end_tile = player:current_tile()
          local movement_offset = player:movement_offset()

          local end_local_x = 0

          if player:facing() == Direction.Right then
            end_local_x = TILE_W
          end

          local end_x = end_tile:x() * TILE_W + end_local_x + movement_offset.x
          local end_y = end_tile:y() * TILE_H + TILE_H // 2 + movement_offset.y

          local progress = time / DURATION
          local global_x = (end_x - start_x) * progress + start_x
          local global_y = (end_y - start_y) * progress + start_y

          -- resolve tile
          local tile = Field.tile_at(
            global_x // TILE_W,
            global_y // TILE_H
          )

          -- resolve local offset
          local elevation = progress * (player:height() * 3 // 4 - spell:height() // 2)

          spell:set_offset(
            global_x % TILE_W - TILE_W // 2,
            global_y % TILE_H - TILE_H // 2 - elevation
          )

          if tile then
            tile:add_entity(spell)
          end
        end

        Field.spawn(spell, spawn_tile)

        return false
      end)
    end)

    action:on_anim_frame(8, function()
      for _, entity in ipairs(inhaling) do
        if not entity:deleted() then
          inhaled[#inhaled + 1] = entity
        end
      end

      inhaling = {}
    end)

    action.on_action_end_func = function()
      for _, entity in ipairs(inhaling) do
        entity:erase()
      end
    end

    return action
  end

  form.calculate_card_charge_time_func = function(self, card_properties)
    if not card_properties.time_freeze then -- only charge nondim chips
      return 40
    end
  end

  form.charged_card_func = function(self, card_properties)
    if card_properties.element == Element.None then -- can only charge null chips
      card_properties.damage = (player:attack_level() * 10) + 50
      return beast_claw(player, card_properties)
    end
    return Action.from_card(player, card_properties) -- to just use the chip normally owise
  end
end
