---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

local ball_texture = Resources.load_texture("tornado.png")
local ball_anim_path = "tornado.animation"

local frame_data = { { 1, 8 }, { 2, 2 }, { 3, 2 }, { 4, 15 } }

local FIXED_CARD_ID = "iSsjGohan.Card.stnd.18.MagnetStage"






function player_init(player)
  player:set_height(70)
  player:set_texture("battle.png")
  player:load_animation("battle.animation")
  player:boost_augment("BattleNetwork6.Program11.FloatShoes", 1)
  player:boost_augment("BattleNetwork6.Program01.SuperArmor", 1)
  player:ignore_negative_tile_effects(true)

  skins:apply_on_input(player, function(alternate_index)
    if alternate_index == 1 then
      player:set_name("MagntMn\u{e001}")
    end
  end)

  local card = CardProperties.from_package(FIXED_CARD_ID, "*")
  player:set_fixed_card(card)


  local emotions = EmotionsLib.implement_supported_full(player)
  emotions.synchro:set_ring_animation_state("BIG")


  local stab_aux_prop = AuxProp.new()
      :require_card_element(Element.Elec)
      :require_card_time_freeze(false)
      :increase_card_damage(30)
  player:add_aux_prop(stab_aux_prop)


  player.normal_attack_func = function()
    return Buster.new(player, false, player:attack_level())
  end

  player.calculate_charge_time_func = function()
    return 75 - math.min(player:charge_level(), 5) * 5
  end

  local special_cd = 0
  player:create_component(Lifetime.ActiveBattle).on_update_func = function()
    if special_cd > 0 then special_cd = special_cd - 1 end
  end


  player.charged_attack_func = function()
    -- 1. 宣告一個空的卡片屬性變數，用來承接接下來被抽中的晶片
    card_props = CardProperties.from_package("BattleNetwork5.card.player.magnetball")
    -- 這裡可以依你的 Balancing 需求，自由微調火塔的傷害係數
    card_props.damage = player:attack_level() * 20 + 5

    -- 3. 完美封裝回傳：不論抽到哪一張卡，最後統一由 Action 丟出去執行
    return Action.from_card(player, card_props)
  end
  local function create_tornado(player, props)
    -- 設定法術隊伍與強制朝左（面向左邊）
    local spell = Spell.new(player:team())
    spell:set_facing(Direction.Left)

    -- Make it look like a fireball
    spell:set_texture(ball_texture)

    -- Set the hit properties
    spell:set_hit_props(props)

    -- Use layering to draw on top of enemies
    local sprite = spell:sprite()
    sprite:set_layer(-1)

    -- obtain and set up the animation so it knows how to draw
    local animation = spell:animation()
    animation:load(ball_anim_path)
    animation:set_state("")
    animation:set_playback(Playback.Loop)

    spell:set_offset(spell:offset().x, -15)

    -- 核心更新邏輯
    spell.on_update_func = function(spell)
      local current_tile = spell:current_tile()

      -- 參考 Moloko 的做法：如果不是邊緣格子，就發動攻擊
      if current_tile and not current_tile:is_edge() then
        -- 使用 attack_entities 扣血，若你的引擎可以用 attack_tile 也可以替換
        current_tile:attack_entities(spell)
      end

      if spell:is_moving() then
        return
      end

      -- 取得下一格（朝左移動）
      local next_tile = current_tile:get_tile(spell:facing(), 1)

      -- 參考 Moloko：如果前面沒格子、是邊緣或無法行走，法術消除
      if not next_tile or next_tile:is_edge() or not next_tile:is_walkable() then
        spell:erase()
        return
      end

      -- Slide to the next tile
      spell:slide(next_tile, 10)
    end

    -- 碰撞觸發時（包含命中目標），立刻消除法術
    spell.on_collision_func = function()
      spell:erase()
    end

    return spell
  end

  -- 玩家技能觸發部分
  player.special_attack_func = function()
    local action = Action.new(player, "CHARACTER_SWING_HAND")
    if special_cd > 0 then return end
    special_cd = 420
    action:override_animation_frames(frame_data)
    action.on_execute_func = function(self, user)
      -- 推力方向改為 Direction.Left
      local hit_props = HitProps.new(
        (5 + (user:attack_level() * 45)),
        Hit.Drag | Hit.flinch | Hit.Flash,
        Element.Elec,
        user:context(),
        Drag.new(Direction.Left, 1)
      )

      self:on_anim_frame(2, function()
        local hilt = self:create_attachment("HILT")
        local hilt_sprite = hilt:sprite()
        hilt_sprite:set_texture(user:texture())
        hilt_sprite:set_layer(-2)
        hilt_sprite:use_root_shader(true)

        local hilt_anim = hilt:animation()
        hilt_anim:copy_from(user:animation())
        hilt_anim:set_state("HAND")

        -- 🎯 精準尋找最右側、且與玩家同橫列（Y 軸相同）的格子
        local player_y = player:current_tile():y()
        local target_facing = Direction.Left -- 最右側格子的 facing 通常是 Direction.Left (朝向玩家場地)

        local spawn_tiles = Field.find_tiles(function(tile)
          -- 條件 1：必須是邊緣格子 (is_edge)
          -- 條件 2：必須與玩家在同一橫列 (Y 軸相同)
          -- 條件 3：朝向必須是 Direction.Left (代表它是右側的大後方邊緣)
          return tile:is_edge() and tile:y() == player_y and tile:facing() == target_facing
        end)

        -- 取得符合條件的格子（理論上只會有一格）
        local spawn_tile = spawn_tiles[1]

        -- 如果防呆找不到（可能自訂地圖規則不同），就用玩家前面那一格當備用，避免 nil 崩潰
        if not spawn_tile then
          spawn_tile = player:get_tile(player:facing(), 1)
        end

        local spell1 = create_tornado(player, hit_props)
        -- 在正確的最右側格子生成
        Field.spawn(spell1, spawn_tile)
      end)
    end

    return action
  end
end
