---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
local bn_assets = require("BattleNetwork.Assets")

local MOON_TEXTURE = Resources.load_texture("B_M_Ray_Moon.png")
local MOON_ANIM_PATH = "B_M_Ray_Moon.animation"

local RAY_TEXTURE = Resources.load_texture("B_M_Ray_Ray.png")
local RAY_ANIM_PATH = "B_M_Ray_Ray.animation"

local BLUE_TEXTURE = Resources.load_texture("B_M_Ray_Blue.png")
local BLUE_ANIM_PATH = "B_M_Ray_Blue.animation"

local EXPLOSION_TEXTURE = bn_assets.load_texture("ring_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("ring_explosion.animation")

local SPELL_EXPLOSION_TEXTURE = bn_assets.load_texture("spell_explosion.png")
local SPELL_EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("spell_explosion.animation")

local APPEAR_SFX = bn_assets.load_audio("appear.ogg")
local CREATE_AUDIO = Resources.load_audio("BMR_create.ogg")
local BEAM_AUDIO = Resources.load_audio("BMR_beam.ogg")
local IMPACT_AUDIO = Resources.load_audio("BMR_attack.ogg")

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

  local moon
  local ray_beam
  local ray_beams_ground = {}  -- 地面のRAY_BEAM 3つ
  local previously_visible

  action.on_execute_func = function()
    previously_visible = user:sprite():visible()

    -- 1. プレイヤーを消す
    user:hide()

    -- 2. 20フレーム後に、プレイヤーの頭上（上に120px）にMOON_FIRSTを出現させる
    ChipNaviLib.create_delay_step(action, 20)

    local spawn_moon_step = action:create_step()
    spawn_moon_step.on_update_func = function()
      spawn_moon_step.on_update_func = nil

      moon = Spell.new(user:team())
      moon:set_facing(user:facing())
      moon:set_hit_props(HitProps.from_card(props, user:context()))
      moon:set_texture(MOON_TEXTURE)

      local moon_animation = moon:animation()
      moon_animation:load(MOON_ANIM_PATH)
      moon_animation:set_state("MOON_FIRST")
      moon_animation:set_playback(Playback.Once)

      -- プレイヤーの頭上69px上に配置
      moon:set_offset(0, -69)
      moon:set_elevation(0)

      Field.spawn(moon, user:current_tile())
      Resources.play_audio(APPEAR_SFX)

      -- 地面にRAY_BEAMを3つ生成（(-15,7）（15,7）（0,-7））
      local ground_beam_offsets = {
        {x = -20, y = 10},
        {x = 20, y = 10},
        {x = 0, y = -15}
      }
      
      for i, offset in ipairs(ground_beam_offsets) do
        local ground_beam = Spell.new(user:team())
        ground_beam:set_facing(user:facing())
        ground_beam:set_texture(BLUE_TEXTURE)
        
        local ground_beam_sprite = ground_beam:sprite()
        ground_beam_sprite:set_layer(1)  -- 自分よりも奥に描画
        ground_beam_sprite:set_offset(offset.x, offset.y)
        
        local ground_beam_animation = ground_beam:animation()
        ground_beam_animation:load(BLUE_ANIM_PATH)
        ground_beam_animation:set_state("BLUE_SKY")
        ground_beam_animation:set_playback(Playback.Once)
        
        ground_beam:set_elevation(0)
        
        Field.spawn(ground_beam, user:current_tile())
        table.insert(ray_beams_ground, ground_beam)
        
        -- アニメーション終了後に削除（BLUE_SKYは6フレーム）
        local beam_timer = 0
        ground_beam.on_update_func = function(self)
          beam_timer = beam_timer + 1
          if beam_timer >= 8 then
            self:erase()
          end
        end
      end

      spawn_moon_step:complete_step()
    end

    -- 3. アニメーションの再生が終わって、20フレーム待つ
    -- MOON_FIRSTは5フレーム × 0.05秒 = 15フレーム程度
    ChipNaviLib.create_delay_step(action, 15)
    ChipNaviLib.create_delay_step(action, 20)

    -- 3体の敵を選んで攻撃
    local attack_enemies_step = action:create_step()
    attack_enemies_step.on_update_func = function()
      attack_enemies_step.on_update_func = nil

      -- 相手チームのエリアにいる敵を取得
      local enemies = Field.find_characters(function(character)
        return character:team() ~= user:team() and character:hittable()
      end)

      -- 攻撃対象のタイルを決定
      local target_tiles = {}
      
      if #enemies >= 4 then
        -- 4体以上：ランダムで3体選択
        local selected_indices = {}
        while #selected_indices < 3 do
          local random_index = math.random(1, #enemies)
          local already_selected = false
          for _, idx in ipairs(selected_indices) do
            if idx == random_index then
              already_selected = true
              break
            end
          end
          if not already_selected then
            table.insert(selected_indices, random_index)
            table.insert(target_tiles, enemies[random_index]:current_tile())
          end
        end
      elseif #enemies == 3 then
        -- 3体：全員攻撃
        for _, enemy in ipairs(enemies) do
          table.insert(target_tiles, enemy:current_tile())
        end
      else
        -- 0-2体：敵がいる場所 + 残りはランダム
        for _, enemy in ipairs(enemies) do
          table.insert(target_tiles, enemy:current_tile())
        end
        
        -- 残りの数だけランダムでタイルを選択
        local needed = 3 - #enemies
        if needed > 0 then
          local enemy_tiles = Field.find_tiles(function(tile)
            return tile:team() ~= user:team() and not tile:is_edge() and tile:state() ~= TileState.Empty
          end)
          
          -- 既に選択されたタイルを除外
          local available_tiles = {}
          for _, tile in ipairs(enemy_tiles) do
            local already_selected = false
            for _, selected_tile in ipairs(target_tiles) do
              if tile:x() == selected_tile:x() and tile:y() == selected_tile:y() then
                already_selected = true
                break
              end
            end
            if not already_selected then
              table.insert(available_tiles, tile)
            end
          end
          
          -- ランダムで選択
          for i = 1, needed do
            if #available_tiles > 0 then
              local random_index = math.random(1, #available_tiles)
              table.insert(target_tiles, available_tiles[random_index])
              table.remove(available_tiles, random_index)
            end
          end
        end
      end

      -- 各タイルに攻撃
      for _, tile in ipairs(target_tiles) do
        -- BLUE_SKY2を生成
        local blue_sky = Spell.new(user:team())
        blue_sky:set_facing(user:facing())
        local sky_hit_props = HitProps.new(
          100,
          Hit.Flinch | Hit.Flash,
          Element.None,
          Element.None,
          user:context(),
          Drag.None
        )
        blue_sky:set_hit_props(sky_hit_props)
        blue_sky:set_texture(BLUE_TEXTURE)
        
        local sky_animation = blue_sky:animation()
        sky_animation:load(BLUE_ANIM_PATH)
        sky_animation:set_state("BLUE_SKY2")
        sky_animation:set_playback(Playback.Once)
        
        blue_sky:sprite():set_offset(0, 0)
        blue_sky:set_elevation(0)
        
        Field.spawn(blue_sky, tile)
        
        -- 攻撃判定とBLUE_GND生成
        local sky_timer = 0
        blue_sky.on_update_func = function(self)
          sky_timer = sky_timer + 1
          
          -- 3フレーム後に攻撃判定（アニメーション半ば）
          if sky_timer == 3 then
            tile:attack_entities(self)
            
            -- BLUE_GNDを生成
            local blue_gnd = Artifact.new()
            blue_gnd:set_texture(BLUE_TEXTURE)
            
            local gnd_animation = blue_gnd:animation()
            gnd_animation:load(BLUE_ANIM_PATH)
            gnd_animation:set_state("BLUE_GND")
            gnd_animation:set_playback(Playback.Once)
            
            blue_gnd:sprite():set_offset(0, 0)
            
            Field.spawn(blue_gnd, tile)
            
            -- BLUE_GND削除タイマー（3フレーム）
            local gnd_timer = 0
            blue_gnd.on_update_func = function()
              gnd_timer = gnd_timer + 1
              if gnd_timer >= 5 then
                blue_gnd:erase()
              end
            end
          end
          
          -- BLUE_SKY2を削除（6フレーム+余裕で8フレーム）
          if sky_timer >= 8 then
            self:erase()
          end
        end
      end

      attack_enemies_step:complete_step()
    end

    ChipNaviLib.create_delay_step(action, 20)

    -- 4. animation state="MOON_TRANS"を20フレームループさせる
    local moon_trans_step = action:create_step()
    moon_trans_step.on_update_func = function()
      moon_trans_step.on_update_func = nil

      if moon and not moon:deleted() then
        local moon_animation = moon:animation()
        moon_animation:set_state("MOON_TRANS")
        moon_animation:set_playback(Playback.Loop)
        Resources.play_audio(CREATE_AUDIO)
      end
      moon_trans_step:complete_step()
    end

    ChipNaviLib.create_delay_step(action, 20)

    -- 5. animation state="MOON_IDLE"で20フレーム待機
    local moon_idle_1_step = action:create_step()
    moon_idle_1_step.on_update_func = function()
      moon_idle_1_step.on_update_func = nil

      if moon and not moon:deleted() then
        local moon_animation = moon:animation()
        moon_animation:set_state("MOON_IDLE")
        moon_animation:set_playback(Playback.Loop)
      end
      moon_idle_1_step:complete_step()
    end

    ChipNaviLib.create_delay_step(action, 20)

    -- 6. animation state="MOON_BEAM"で80フレームループ
    local moon_beam_step = action:create_step()
    moon_beam_step.on_update_func = function()
      moon_beam_step.on_update_func = nil

      if moon and not moon:deleted() then
        local moon_animation = moon:animation()
        moon_animation:set_state("MOON_BEAM")
        moon_animation:set_playback(Playback.Loop)
        Resources.play_audio(BEAM_AUDIO)

        -- RAY_BEAMを同じ位置に作成
        ray_beam = Spell.new(user:team())
        ray_beam:set_facing(user:facing())
        ray_beam:set_texture(RAY_TEXTURE)
        
        local ray_animation = ray_beam:animation()
        ray_animation:load(RAY_ANIM_PATH)
        ray_animation:set_state("RAY_BEAM")
        ray_animation:set_playback(Playback.Loop)
        
        -- MOONと同じ位置とオフセットを設定
        ray_beam:sprite():set_offset(0, -69)
        ray_beam:set_elevation(0)
        
        Field.spawn(ray_beam, moon:current_tile())
        
        -- 3マス前のタイルに継続ダメージ攻撃を配置
        local beam_target_tile = user:current_tile():get_tile(user:facing(), 3)
        if beam_target_tile and not beam_target_tile:is_edge() then
          -- 80フレーム間、毎フレーム攻撃判定を行うコンポーネントを作成
          local beam_attack_component = user:create_component(Lifetime.Battle)
          local beam_attack_timer = 0
          
          beam_attack_component.on_update_func = function()
            beam_attack_timer = beam_attack_timer + 1
            
            -- 2フレームごとに攻撃を生成
            if beam_attack_timer <= 80 and beam_attack_timer % 2 == 0 then
              local beam_attack = Spell.new(user:team())
              beam_attack:set_facing(user:facing())
              
              -- 攻撃プロパティを設定
              local beam_hit_props = HitProps.from_card(props, user:context())
              beam_hit_props.damage = 10  -- 2フレームごとに10ダメージ
              beam_hit_props.flags = beam_hit_props.flags | Hit.PierceInvis | Hit.PierceGuard
              beam_attack:set_hit_props(beam_hit_props)
              
              -- 見えないように設定（攻撃判定のみ）
              beam_attack:sprite():set_visible(false)
              
              Field.spawn(beam_attack, beam_target_tile)
              
              -- Uninstall効果を適用
              beam_attack.on_attack_func = function(self, other)
                if not other:deleted() and Player.from(other) then
                  -- Uninstallステータスを適用
                  other:apply_status(Hit.Uninstall, 1)
                end
              end
              
              -- 即座に攻撃判定を実行してから削除
              beam_attack.on_spawn_func = function(self)
                beam_target_tile:attack_entities(self)
                self:erase()
              end
            end
            
            -- 80フレーム経過したらコンポーネントを削除
            if beam_attack_timer >= 80 then
              beam_attack_component:eject()
            end
          end
        end
      end
      moon_beam_step:complete_step()
    end

    ChipNaviLib.create_delay_step(action, 80)

    -- 7. RAY_BEAMを削除してMOON_IDLEに変更
    local cleanup_step = action:create_step()
    cleanup_step.on_update_func = function()
      cleanup_step.on_update_func = nil
      
      -- RAY_BEAMを削除
      if ray_beam and not ray_beam:deleted() then
        ray_beam:erase()
        ray_beam = nil
      end
      
      -- MOONアニメーションをIDLEに変更
      if moon and not moon:deleted() then
        local moon_animation = moon:animation()
        moon_animation:set_state("MOON_IDLE")
        moon_animation:set_playback(Playback.Loop)
      end
      
      cleanup_step:complete_step()
    end

    ChipNaviLib.create_delay_step(action, 10)

    -- 8. MOONをMOON_METERに変更して3タイル前に突撃攻撃
    local mrs_attack_step = action:create_step()
    mrs_attack_step.on_update_func = function()
      mrs_attack_step.on_update_func = nil

      if moon and not moon:deleted() then
        -- 3タイル前のタイルを取得
        local target_tile = user:current_tile():get_tile(user:facing(), 3)
        
        if target_tile then
          -- MOONアニメーションをMOON_METERに変更
          local moon_animation = moon:animation()
          moon_animation:set_state("MOON_METER")
          moon_animation:set_playback(Playback.Loop)
          moon:sprite():set_layer(-2)
          
          -- 初期オフセット（現在の位置）
          local initial_offset_x = 0
          local initial_offset_y = -69
          
          -- ターゲットオフセット（3タイル前の地面）
          local target_offset_x = 0
          if user:facing() == Direction.Right then
            target_offset_x = 3 * 40  -- 右に3タイル分
          elseif user:facing() == Direction.Left then
            target_offset_x = -3 * 40  -- 左に3タイル分
          end
          local target_offset_y = -15  -- 地面レベル
          
          -- MOONはuser:current_tile()に残す（teleportしない）
          local time = 0
          local duration = 30
          
          moon.on_update_func = function(self)
            time = time + 1
            
            if time >= duration then
              -- 着弾時の処理
              target_tile:set_highlight(Highlight.Flash)
              self:set_offset(target_offset_x, target_offset_y)
              
              -- 中心タイルに100ダメージ攻撃
              local center_hit_props = HitProps.new(
                100,
                Hit.Flinch | Hit.Flash | Hit.PierceGuard | Hit.PierceGround,
                Element.None,
                Element.None,
                user:context(),
                Drag.None
              )
              local center_spell = Spell.new(self:team())
              center_spell:set_hit_props(center_hit_props)
              center_spell.on_update_func = function(s)
                s:attack_tile()
                s:erase()
              end
              Field.spawn(center_spell, target_tile)
              
              -- 周囲8マスに範囲攻撃
              local around_hit_props = HitProps.new(
                100,
                Hit.Flinch | Hit.Flash,
                Element.None,
                Element.None,
                user:context(),
                Drag.None
              )
              
              local center_x = target_tile:x()
              local center_y = target_tile:y()
              for x = center_x - 1, center_x + 1 do
                for y = center_y - 1, center_y + 1 do
                  if x ~= center_x or y ~= center_y then
                    local around_tile = Field.tile_at(x, y)
                    if around_tile and not around_tile:is_edge() then
                      around_tile:set_highlight(Highlight.Flash)
                      local around_spell = Spell.new(self:team())
                      around_spell:set_hit_props(around_hit_props)
                      around_spell.on_update_func = function(s)
                        s:attack_tile()
                        s:erase()
                      end
                      Field.spawn(around_spell, around_tile)
                      around_tile:set_state(TileState.Cracked)
                    end
                  end
                end
              end
              
              -- 爆発音
              Resources.play_audio(IMPACT_AUDIO)
              target_tile:set_state(TileState.Cracked)
              
              -- Ring爆発エフェクト
              local explosion = Artifact.new()
              explosion:set_texture(EXPLOSION_TEXTURE)
              explosion:sprite():set_layer(-2)
              
              local explosion_anim = explosion:animation()
              explosion_anim:load(EXPLOSION_ANIM_PATH)
              explosion_anim:set_state("DEFAULT")
              explosion_anim:set_playback(Playback.Once)
              explosion_anim:on_complete(function()
                explosion:erase()
              end)
              
              Field.spawn(explosion, target_tile)
              
              -- Spell爆発エフェクト
              local spell_explosion = Artifact.new()
              spell_explosion:set_texture(SPELL_EXPLOSION_TEXTURE)
              spell_explosion:sprite():set_layer(-2)
              
              local spell_explosion_anim = spell_explosion:animation()
              spell_explosion_anim:load(SPELL_EXPLOSION_ANIM_PATH)
              spell_explosion_anim:set_state("DEFAULT")
              spell_explosion_anim:set_playback(Playback.Once)
              spell_explosion_anim:on_complete(function()
                spell_explosion:erase()
              end)
              
              Field.spawn(spell_explosion, target_tile)
              
              -- 画面揺れ
              Field.shake(10, 30)
              
              self:erase()
              return
            end
            
            -- 滑らかな移動（初期位置からターゲット位置へ）
            local progress = time / duration
            local current_x = initial_offset_x + (target_offset_x - initial_offset_x) * progress
            local current_y = initial_offset_y + (target_offset_y - initial_offset_y) * progress
            self:set_offset(current_x, current_y)
          end
        else
          -- 3タイル前のタイルが存在しない場合、MOONを消去
          moon:erase()
          moon = nil
        end
      end
      
      mrs_attack_step:complete_step()
    end

    -- MOON演出完了待機
    local wait_moon_complete_step = action:create_step()
    local wait_frames = 0
    wait_moon_complete_step.on_update_func = function()
      -- MOONが削除されるまで待つ
      if moon and not moon:deleted() then
        return
      end
      
      -- MOONが削除されてから20フレーム待機
      wait_frames = wait_frames + 1
      if wait_frames >= 20 then
        wait_moon_complete_step:complete_step()
      end
    end

    -- プレイヤーを再表示
    local user_reappear_step = action:create_step()
    user_reappear_step.on_update_func = function()
      user_reappear_step.on_update_func = nil

      if previously_visible then
        user:reveal()
      end
      user_reappear_step:complete_step()
    end

    -- 終了前の待機
    ChipNaviLib.create_delay_step(action, 40)
  end

  action.on_action_end_func = function()
    if previously_visible ~= nil then
      if previously_visible then
        user:reveal()
      else
        user:hide()
      end
    end

    if ray_beam and not ray_beam:deleted() then
      ray_beam:erase()
    end
    
    -- 地面のRAY_BEAMを削除
    for _, ground_beam in ipairs(ray_beams_ground) do
      if ground_beam and not ground_beam:deleted() then
        ground_beam:erase()
      end
    end

    if moon and not moon:deleted() then
      moon:erase()
    end
  end

  return action
end
