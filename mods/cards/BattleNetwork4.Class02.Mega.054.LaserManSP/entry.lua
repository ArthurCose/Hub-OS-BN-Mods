---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
local bn_assets = require("BattleNetwork.Assets")
local bn_assets_ring = require("Purin.Libraries")

local BEAM_TEXTURE = bn_assets_ring.load_texture("navi_laserman_beam.png")
local BEAM_ANIM_PATH = bn_assets_ring.fetch_animation_path("navi_laserman_beam.animation")

local NAVI_TEXTURE = bn_assets_ring.load_texture("navi_laserman.png")
local NAVI_ANIM_PATH = bn_assets_ring.fetch_animation_path("navi_laserman.animation")

local APPEAR_SFX = bn_assets.load_audio("appear.ogg")
local ATTACK_AUDIO = bn_assets_ring.load_audio("laserman_hand.ogg")

---@param user Entity
---@param index number
function card_mutate(user, index)
  -- No mutation needed for LaserMan
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
  local action = Action.new(user)
  action:set_lockout(ActionLockout.new_sequence())

  local laserman
  local previously_visible
  local beam
  local green_beam_hit_targets = {}  -- 緑ビームに当たったエンティティを記録

  action.on_execute_func = function()
    previously_visible = user:sprite():visible()

    laserman = Spell.new(user:team())
    laserman:set_facing(user:facing())
    laserman:set_hit_props(HitProps.from_card(props, user:context()))
    laserman:hide()
    laserman:set_texture(NAVI_TEXTURE)

    local laserman_animation = laserman:animation()
    laserman_animation:load(NAVI_ANIM_PATH)
    laserman_animation:set_state("CHARACTER_IDLE")
    laserman_animation:set_playback(Playback.Loop)

    laserman:set_height(laserman:sprite():origin().y)

    Field.spawn(laserman, user:current_tile())

    -- ユーザー退場
    local swap_in_step = action:create_step()
    swap_in_step.on_update_func = function()
      swap_in_step.on_update_func = nil

      ChipNaviLib.exit(user, function()
        ChipNaviLib.delay_for_swap(function()
          if not laserman:current_tile():is_walkable() then
            ChipNaviLib.enter(user, function()
              action:end_action()
            end)
            return
          end
          
          Resources.play_audio(APPEAR_SFX)
          swap_in_step:complete_step()
        end)
      end)
    end

    -- LaserMan点滅登場
    local max_flicker_time = 16
    local flicker_time = 0
    local color = Color.new(0, 0, 0)
    local flicker_laserman_step = action:create_step()
    flicker_laserman_step.on_update_func = function()
      if flicker_time % 2 == 0 then
        local v = (1 - flicker_time / max_flicker_time) * 255
        color.r = v
        color.g = v
        color.b = v
        laserman:set_color(color)
        laserman:reveal()
      else
        laserman:hide()
      end

      flicker_time = flicker_time + 1

      if flicker_time >= max_flicker_time then
        laserman:reveal()
        flicker_laserman_step:complete_step()
      end
    end

    -- 登場後30フレーム待機
    ChipNaviLib.create_delay_step(action, 30)

    -- 攻撃前の構えステップ (LASER_BEAM)
    local pre_attack_step = action:create_step()
    pre_attack_step.on_update_func = function()
      pre_attack_step.on_update_func = nil

      local laserman_anim = laserman:animation()
      laserman_anim:set_state("LASER_BEAM")
      laserman_anim:set_playback(Playback.Loop)
      pre_attack_step:complete_step()
    end

    -- 構え後10フレーム待機
    ChipNaviLib.create_delay_step(action, 10)

    -- ビームの色を保存する変数（外側のスコープで定義）
    local beam_state_prefix = "NORMAL_"

    -- 攻撃ステップ
    local attack_step = action:create_step()
    attack_step.on_update_func = function()
      attack_step.on_update_func = nil

      -- ボタン入力チェックで色を決定
      if user:input_has(Input.Held.Shoot) then
        -- 通常攻撃ボタン
        beam_state_prefix = "GLAY_"
      elseif user:input_has(Input.Held.Use) then
        -- カード使用ボタン
        beam_state_prefix = "PINK_"
      elseif user:input_has(Input.Held.Up) then
        -- 上ボタン
        beam_state_prefix = "BLUE_"
      elseif user:input_has(Input.Held.Down) then
        -- 下ボタン
        beam_state_prefix = "GREEN_"
      elseif user:input_has(Input.Held.Left) then
        -- 左ボタン
        beam_state_prefix = "RED_"
      elseif user:input_has(Input.Held.Right) then
        -- 右ボタン
        beam_state_prefix = "YELLOW_"
      end

      local laserman_anim = laserman:animation()
      laserman_anim:set_state("LASER_BEAM_FIRE")
      laserman_anim:set_playback(Playback.Loop)

      -- ビーム生成
      beam = Spell.new(user:team())
      beam:set_facing(user:facing())
      local beam_sprite = beam:sprite()

      beam_sprite:set_layer(-20)
      beam_sprite:set_texture(BEAM_TEXTURE)

      local beam_animation = beam:animation()
      beam_animation:load(BEAM_ANIM_PATH)
      beam:set_elevation(40)

      -- 色に応じてHitPropsを設定
      local hit_props = HitProps.from_card(props, user:context())
      
      -- すべてのビームにFlinchとFlashを確実に適用
      hit_props.flags = hit_props.flags | Hit.Flinch | Hit.Flash
      
      if beam_state_prefix == "GREEN_" then
        -- 緑: Uninstall (全Augment解除) + Flinch + Flash
        hit_props.flags = hit_props.flags | Hit.Uninstall
      elseif beam_state_prefix == "GLAY_" then
        -- グレー: HPバグ付与 + Flinch + Flash
        hit_props.flags = hit_props.flags & ~Hit.mutual_exclusions_for(Hit.BattleHPBug) | Hit.BattleHPBug
      end
      -- 赤、青、黄、ピンク、通常のビームはFlinchとFlashのみ
      
      beam:set_hit_props(hit_props)

      beam_animation:set_state(beam_state_prefix .. "1")
      beam_animation:set_playback(Playback.Loop)

      -- 前方のタイルリストを作成
      local forward_list = {}
      local x = 1
      while true do
        local check_tile = user:current_tile():get_tile(user:facing(), x)
        if check_tile == nil or check_tile:is_edge() then
          break
        else
          table.insert(forward_list, check_tile)
        end
        x = x + 1
      end

      -- 攻撃判定を40フレーム後から開始
      local attack_delay_frames = 40
      local attack_enabled = false
      local hit_entities = {}  -- 既に効果を適用したエンティティを記録
      local red_beam_hit_entities = {}  -- REDビームのCustom-効果を適用したエンティティを記録
      
      beam.on_update_func = function(self)
        if attack_delay_frames > 0 then
          attack_delay_frames = attack_delay_frames - 1
          if attack_delay_frames == 0 then
            attack_enabled = true
          end
        end
        
        if attack_enabled then
          -- 40フレーム目に攻撃判定
          for i = 1, #forward_list, 1 do
            forward_list[i]:attack_entities(self)
          end
          attack_enabled = false
        end
      end
      
      -- on_attack_funcで特殊効果を処理（1回のみ）
      beam.on_attack_func = function(self, other)
        -- 自分自身には効果を適用しない
        if other:id() == user:id() then
          return
        end
        
        -- 同じチームのエンティティには効果を適用しない
        if other:team() == user:team() then
          return
        end
        
        -- 特殊効果は1回のみ適用
        if hit_entities[other:id()] then
          return
        end
        hit_entities[other:id()] = true
        
        if beam_state_prefix == "RED_" then
            -- 赤: カード枚数-1（1回のみ）
            if not other:deleted() and Player.from(other) and not red_beam_hit_entities[other:id()] then
              red_beam_hit_entities[other:id()] = true
              other:boost_augment("BattleNetwork6.Bugs.Custom-", 1)
            end
            
          elseif beam_state_prefix == "BLUE_" then
            -- 青: バスターレベルを直接リセット
              if not other:deleted() and Player.from(other) and not red_beam_hit_entities[other:id()] then
              red_beam_hit_entities[other:id()] = true
              other:boost_augment("BattleNetwork4.LaserMan.BusterDebuff", 1)
            end
            
            
          elseif beam_state_prefix == "YELLOW_" then
            -- 黄色: チャージ攻撃をFalzar式に変更
            -- other.charged_attack_func = function(self)
            --   return Buster.new(self, true, 10)
            -- end
            for _, augment in ipairs(Player:augments()) do
              augment.charged_attack_func = nil
            end
            
          elseif beam_state_prefix == "PINK_" then
            -- ピンク: ダメージ吸収
            local hit_props = self:copy_hit_props()
            local damage = hit_props.damage
            if damage > 0 then
              user:set_health(user:health() + damage)
            end
            
          elseif beam_state_prefix == "GREEN_" then
            -- 緑: ヒットしたエンティティを記録
            if not other:deleted() and Player.from(other) then
              green_beam_hit_targets[other:id()] = other
            end
            
            
          end
      end
      
      if #forward_list > 0 then
        Field.spawn(beam, forward_list[1])
      end

      Resources.play_audio(ATTACK_AUDIO, AudioBehavior.NoOverlap)
      attack_step:complete_step()
    end

    -- _1を5フレーム
    ChipNaviLib.create_delay_step(action, 5)

    -- _2に切り替え
    local beam_anim_2_step = action:create_step()
    beam_anim_2_step.on_update_func = function()
      beam_anim_2_step.on_update_func = nil

      if beam and not beam:deleted() and beam_state_prefix then
        local beam_animation = beam:animation()
        beam_animation:set_state(beam_state_prefix .. "2")
        beam_animation:set_playback(Playback.Loop)
      end
      beam_anim_2_step:complete_step()
    end

    -- _2を5フレーム
    ChipNaviLib.create_delay_step(action, 5)

    -- _3に切り替え
    local beam_anim_3_step = action:create_step()
    beam_anim_3_step.on_update_func = function()
      beam_anim_3_step.on_update_func = nil

      if beam and not beam:deleted() and beam_state_prefix then
        local beam_animation = beam:animation()
        beam_animation:set_state(beam_state_prefix .. "3")
        beam_animation:set_playback(Playback.Loop)
      end
      beam_anim_3_step:complete_step()
    end

    -- _3を70フレーム
    ChipNaviLib.create_delay_step(action, 70)

    -- _2に切り替え
    local beam_anim_2_end_step = action:create_step()
    beam_anim_2_end_step.on_update_func = function()
      beam_anim_2_end_step.on_update_func = nil

      if beam and not beam:deleted() and beam_state_prefix then
        local beam_animation = beam:animation()
        beam_animation:set_state(beam_state_prefix .. "2")
        beam_animation:set_playback(Playback.Loop)
      end
      beam_anim_2_end_step:complete_step()
    end

    -- _2を5フレーム
    ChipNaviLib.create_delay_step(action, 5)

    -- _1に切り替え
    local beam_anim_1_end_step = action:create_step()
    beam_anim_1_end_step.on_update_func = function()
      beam_anim_1_end_step.on_update_func = nil

      if beam and not beam:deleted() and beam_state_prefix then
        local beam_animation = beam:animation()
        beam_animation:set_state(beam_state_prefix .. "1")
        beam_animation:set_playback(Playback.Loop)
      end
      beam_anim_1_end_step:complete_step()
    end

    -- _1を5フレーム
    ChipNaviLib.create_delay_step(action, 5)

    -- ビームを消すステップ
    local beam_end_step = action:create_step()
    beam_end_step.on_update_func = function()
      beam_end_step.on_update_func = nil

      if beam and not beam:deleted() then
        beam:erase()
        beam = nil
      end
      beam_end_step:complete_step()
    end

    -- 攻撃後の構えステップ (LASER_BEAM_REVERSE)
    local post_attack_step = action:create_step()
    post_attack_step.on_update_func = function()
      post_attack_step.on_update_func = nil

      local laserman_anim = laserman:animation()
      laserman_anim:set_state("LASER_BEAM_REVERSE")
      laserman_anim:set_playback(Playback.Loop)
      post_attack_step:complete_step()
    end

    -- 構え解除10フレーム
    ChipNaviLib.create_delay_step(action, 10)

    -- IDLEに戻る
    local idle_return_step = action:create_step()
    idle_return_step.on_update_func = function()
      idle_return_step.on_update_func = nil
      local laserman_anim = laserman:animation()
      laserman_anim:set_state("CHARACTER_IDLE")
      laserman_anim:set_playback(Playback.Loop)
      idle_return_step:complete_step()
    end

    -- 発射終了後40フレーム待橛
    ChipNaviLib.create_delay_step(action, 20)

    -- LaserMan退場
    local laserman_exit_step = action:create_step()
    laserman_exit_step.on_update_func = function()
      laserman_exit_step.on_update_func = nil

      ChipNaviLib.exit(laserman, function()
        laserman_exit_step:complete_step()
      end)
    end

    -- LaserMan退場後20フレーム待機
    ChipNaviLib.create_delay_step(action, 20)

    -- ユーザー再出現
    ChipNaviLib.create_enter_step(action, user)

    -- 再出現後40フレーム待機してから終了
    ChipNaviLib.create_delay_step(action, 40)
  end

  action.on_action_end_func = function()
    -- 緑ビームに当たったエンティティにFlinch効果を適用
    for entity_id, entity in pairs(green_beam_hit_targets) do
      if not entity:deleted() then
        entity:apply_status(Hit.Flinch, 1)
      end
    end
    
    if previously_visible ~= nil then
      if previously_visible then
        user:reveal()
      else
        user:hide()
      end
    end

    if beam and not beam:deleted() then
      beam:erase()
    end

    if laserman then
      laserman:delete()
    end
  end

  return action
end
