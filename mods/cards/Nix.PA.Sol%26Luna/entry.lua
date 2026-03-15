---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")
local bn_assets = require("BattleNetwork.Assets")

-- M.R.Sun assets
local MRS_TEXTURE = Resources.load_texture("../BattleNetwork4.Class03.Giga.001.MRS/MeteorRedSun.png")
local MRS_ANIM_PATH = (_folder_path .. "../BattleNetwork4.Class03.Giga.001.MRS/MeteorRedSun.animation")

local METEOR_TEXTURE = bn_assets.load_texture("meteor.png")
local METEOR_ANIM_PATH = bn_assets.fetch_animation_path("meteor.animation")
local METEOR_AUDIO = bn_assets.load_audio("meteor_land.ogg")

local EXPLOSION_TEXTURE = bn_assets.load_texture("ring_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("ring_explosion.animation")

local spawn_audio = Resources.load_audio("../BattleNetwork4.Class03.Giga.001.MRS/MRS_appear.ogg")
local create_audio = Resources.load_audio("../BattleNetwork4.Class03.Giga.001.MRS/MRS_create.ogg")
local impact_audio = Resources.load_audio("../BattleNetwork4.Class03.Giga.001.MRS/MRS_attack.ogg")
local SPELL_EXPLOSION_TEXTURE = bn_assets.load_texture("spell_explosion.png")
local SPELL_EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("spell_explosion.animation")

-- B.M.Ray assets
local MOON_TEXTURE = Resources.load_texture("../BattleNetwork4.Class03.Giga.001.BMR/B_M_Ray_Moon.png")
local MOON_ANIM_PATH = (_folder_path .. "../BattleNetwork4.Class03.Giga.001.BMR/B_M_Ray_Moon.animation")

local RAY_TEXTURE = Resources.load_texture("../BattleNetwork4.Class03.Giga.001.BMR/B_M_Ray_Ray.png")
local RAY_ANIM_PATH = (_folder_path .. "../BattleNetwork4.Class03.Giga.001.BMR/B_M_Ray_Ray.animation")

local BLUE_TEXTURE = Resources.load_texture("../BattleNetwork4.Class03.Giga.001.BMR/B_M_Ray_Blue.png")
local BLUE_ANIM_PATH = (_folder_path .. "../BattleNetwork4.Class03.Giga.001.BMR/B_M_Ray_Blue.animation")

local BEAM_AUDIO = Resources.load_audio("../BattleNetwork4.Class03.Giga.001.BMR/BMR_beam.ogg")
local APPEAR_SFX = bn_assets.load_audio("appear.ogg")

local function create_impact_explosion(tile, team)
    local explosion = Spell.new(team)
    explosion:set_texture(EXPLOSION_TEXTURE)
    
    local new_anim = explosion:animation()
    new_anim:load(EXPLOSION_ANIM_PATH)
    new_anim:set_state("DEFAULT")
    
    explosion:sprite():set_layer(-2)
    
    Resources.play_audio(METEOR_AUDIO)
    
    explosion.on_spawn_func = function()
        Field.shake(5, 18)
    end
    
    Field.spawn(explosion, tile)
    
    new_anim:on_complete(function()
        explosion:erase()
    end)
end

local function create_meteor(player, props, target_tile)
    local meteor = Spell.new(player:team())
    
    meteor:set_tile_highlight(Highlight.Flash)
    meteor:set_facing(player:facing())
    
    local hit_props = HitProps.new(
        40,
        Hit.Flinch | Hit.Flash,
        Element.None,
        Element.None,
        player:context(),
        Drag.None
    )
    meteor:set_hit_props(hit_props)
    
    meteor:set_texture(METEOR_TEXTURE)
    
    local anim = meteor:animation()
    anim:load(METEOR_ANIM_PATH)
    anim:set_state("DEFAULT")
    meteor:sprite():set_layer(-2)
    
    -- プレイヤーの位置から目標タイルへの逆方向を計算（初期オフセット用）
    -- 一番近い敵から3マス前のタイルを取得
    local start_tile = nil
    local nearest_enemy = Field.find_nearest_characters(player, function(c)
        return c:team() ~= player:team() and c:hittable()
    end)[1]
    if nearest_enemy then
        local enemy_tile = nearest_enemy:current_tile()
        local x = enemy_tile:x()
        if player:team() == Team.Red then
            x = x - 3
        else
            x = x + 3
        end
        local y = enemy_tile:y()
        local candidate = Field.tile_at(x, y)
        if candidate then
            start_tile = candidate
        end
    end
    if not start_tile then
        start_tile = player:current_tile()
    end
    local dx = (start_tile:x() - target_tile:x()) * 40 -- タイルの幅40ピクセル
    local dy = (start_tile:y() - target_tile:y()) * 24 -- タイルの高さ24ピクセル
    
    -- facingに応じて初期x座標を調整
    local offset_x = -40
    local adjust_x = 63
    if player:facing() == Direction.Left then
        offset_x = 40
        adjust_x = -63
    end
    
    -- 初期オフセットをMeteorRedSunの位置に設定
    meteor:set_offset(dx + offset_x + adjust_x, dy - 108 + 66)
    
    local time = 0
    local duration = 30 
    
    meteor.on_update_func = function(self)
        time = time + 1
        
        if time >= duration then
            target_tile:set_highlight(Highlight.Flash)
            self:attack_tile()
            create_impact_explosion(target_tile, self:team())
            self:erase()
            return
        end
        
        local progress = time / duration
        local current_x = (dx + offset_x + adjust_x) * (1 - progress)
        local current_y = (dy - 108 + 66) * (1 - progress)
        meteor:set_offset(current_x, current_y)
    end
    
    return meteor
end

local function create_mrs_attack(player, props, target_tile)
    local mrs_spell = Spell.new(player:team())
    
    mrs_spell:set_facing(player:facing())
    
    mrs_spell:set_hit_props(HitProps.from_card(props, player:context(), Drag.None))
    
    mrs_spell:set_texture(MRS_TEXTURE)
    
    local anim = mrs_spell:animation()
    anim:load(MRS_ANIM_PATH)
    anim:set_state("area_attack")
    mrs_spell:sprite():set_layer(-2)
    
    -- 一番近い敵から3マス前のタイルを取得
    local start_tile = nil
    local nearest_enemy = Field.find_nearest_characters(player, function(c)
        return c:team() ~= player:team() and c:hittable()
    end)[1]
    if nearest_enemy then
        local enemy_tile = nearest_enemy:current_tile()
        local x = enemy_tile:x()
        if player:team() == Team.Red then
            x = x - 3
        else
            x = x + 3
        end
        local y = enemy_tile:y()
        local candidate = Field.tile_at(x, y)
        if candidate then
            start_tile = candidate
        end
    end
    if not start_tile then
        start_tile = player:current_tile()
    end
    local dx = (start_tile:x() - target_tile:x()) * 40
    local dy = (start_tile:y() - target_tile:y()) * 24
    
    local offset_x = -50
    if player:facing() == Direction.Left then
        offset_x = 50
    end
    
    local target_offset_x = -63
    local target_offset_y = -66
    if player:facing() == Direction.Left then
        target_offset_x = 63
    end
    
    mrs_spell:set_offset(dx + offset_x, dy - 108)
    
    local time = 0
    local duration = 30
    
    mrs_spell.on_update_func = function(self)
        time = time + 1
        
        if time >= duration then
            target_tile:set_highlight(Highlight.Flash)
            self:set_offset(target_offset_x, target_offset_y)
            
            -- 中心タイルに200 fire damage
            local center_hit_props = HitProps.new(
                200,
                Hit.Flinch | Hit.Flash | Hit.PierceGuard | Hit.PierceGround,
                Element.Fire,
                player:context(),
                Drag.None
            )
            self:set_hit_props(center_hit_props)
            self:attack_tile()
            
            local around_hit_props = HitProps.new(
                100,
                Hit.Flinch | Hit.Flash,
                Element.Fire,
                player:context(),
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
            Resources.play_audio(impact_audio)
            target_tile:set_state(TileState.Cracked)
            
            create_impact_explosion(target_tile, self:team())
            
            local spell_explosion = Artifact.new()
            spell_explosion:set_texture(SPELL_EXPLOSION_TEXTURE)
            spell_explosion:sprite():set_layer(-2)
            
            local spell_explosion_anim = spell_explosion:animation()
            spell_explosion_anim:load(SPELL_EXPLOSION_ANIM_PATH)
            spell_explosion_anim:set_state("DEFAULT")
            spell_explosion_anim:on_complete(function()
                spell_explosion:erase()
            end)
            
            Field.spawn(spell_explosion, target_tile)
            
            Field.shake(10, 30)
            self:erase()
            return
        end
        
        local progress = time / duration
        local current_x = (dx + offset_x) * (1 - progress) + target_offset_x * progress
        local current_y = (dy - 108) * (1 - progress) + target_offset_y * progress
        mrs_spell:set_offset(current_x, current_y)
    end
    
    return mrs_spell
end

function card_init(user, props)

    local action = Action.new(user, "CARD_USE")
    action:set_lockout(ActionLockout.new_sequence())
    action.on_execute_func = function()
    user:hide()
    local moon
    local ray_beam
    local ray_beams_ground = {}  -- 地面のRAY_BEAM 3つ
    local previously_visible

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

        -- 一番近い敵の座標を基準に、赤側ならxを-3、青側ならxを+3する
        local nearest_enemy = Field.find_nearest_characters(user, function(c)
            return c:team() ~= user:team() and c:hittable()
        end)[1]
        local base_x, base_y
        if nearest_enemy then
            base_x = nearest_enemy:current_tile():x()
            base_y = nearest_enemy:current_tile():y()
            if user:team() == Team.Red then
                base_x = base_x - 3
            else
                base_x = base_x + 3
            end
        else
            base_x = user:current_tile():x()
            base_y = user:current_tile():y()
        end
        -- 再生位置を一番近い敵の座標基準に
        local spawn_tile = Field.tile_at(base_x, base_y)
         -- プレイヤーの頭上69px上に配置
        moon:set_offset(0, -69)
        moon:set_elevation(0)

        if spawn_tile then
            Field.spawn(moon, spawn_tile)
        else
            Field.spawn(moon, user:current_tile())
        end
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

            
            if spawn_tile then
                Field.spawn(ground_beam, spawn_tile)
            else
                Field.spawn(ground_beam, user:current_tile())
            end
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
            200,
            Hit.Flinch | Hit.Flash,
            Element.Sword,
            Element.Break,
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
            if sky_timer >= 14 then
                self:erase()
                end
            end
        end
        ChipNaviLib.create_delay_step(action, 40)
        if moon and not moon:deleted() then
            moon:sprite():set_visible(false)  -- 一時的に非表示
        end
        attack_enemies_step:complete_step()
    end
   
    ChipNaviLib.create_delay_step(action, 30)

    -- meteor攻撃step
    local meteor_step = action:create_step()
    meteor_step.on_update_func = function()
        if not meteor_step._initialized then
            meteor_step._initialized = true
            meteor_step._frame_count = 0
            meteor_step._meteors_finished = false
            meteor_step._spawn_artifact = nil
            meteor_step._user_x = nil
            meteor_step._user_y = nil
            meteor_step._tile_list = nil
            meteor_step._meteor_spawn_timings = nil
            meteor_step._tile_list_index = 1
            meteor_step._timing_index = 1
            meteor_step._meteor_checks = 0

            user:hide()

            -- spawn アニメーションを再生
            meteor_step._spawn_artifact = Artifact.new()
            meteor_step._spawn_artifact:set_texture(MRS_TEXTURE)
            local spawn_anim = meteor_step._spawn_artifact:animation()
            spawn_anim:load(MRS_ANIM_PATH)
            spawn_anim:set_state("spawn")

            local offset_x = -40
            if user:facing() == Direction.Left then
                offset_x = 40
            end
            meteor_step._spawn_artifact:set_offset(offset_x, -108)

            -- 一番近い敵から3マス前のタイルを取得
            local nearest_enemy = Field.find_nearest_characters(user, function(c)
                return c:team() ~= user:team() and c:hittable()
            end)[1]
            local tile = user:current_tile()
            if nearest_enemy then
                local enemy_tile = nearest_enemy:current_tile()
                local x = enemy_tile:x()
                if user:team() == Team.Red then
                    x = x - 3
                else
                    x = x + 3
                end
                local y = enemy_tile:y()
                local candidate = Field.tile_at(x, y)
                if candidate then
                    tile = candidate
                end
            end
            Field.spawn(meteor_step._spawn_artifact, tile)
            Resources.play_audio(spawn_audio)

            meteor_step._user_x = tile:x()
            meteor_step._user_y = tile:y()

            -- 前方3タイルの位置を計算
            local center_x = meteor_step._user_x
            if user:facing() == Direction.Right then
                center_x = meteor_step._user_x + 3
            elseif user:facing() == Direction.Left then
                center_x = meteor_step._user_x - 3
            end

            -- center_x, center_yを一番近い敵のタイルに変更。敵がいない場合は従来通り
            meteor_step._tile_list = {}
            local nearest_enemy = Field.find_nearest_characters(user, function(c)
                return c:team() ~= user:team() and c:hittable()
            end)[1]
            local center_tile = nil
            if nearest_enemy then
                center_tile = nearest_enemy:current_tile()
            else
                center_tile = Field.tile_at(center_x, meteor_step._user_y)
            end
            if center_tile then
                for i = 1, 5 do
                    table.insert(meteor_step._tile_list, center_tile)
                end
            end

            meteor_step._meteor_spawn_timings = {}
            for i = 0, 4 do
                table.insert(meteor_step._meteor_spawn_timings, 40 + (10 * i))
            end
        end

        local frame_count = meteor_step._frame_count
        local meteor_checks = meteor_step._meteor_checks
        local tile_list = meteor_step._tile_list
        local meteor_spawn_timings = meteor_step._meteor_spawn_timings
        local tile_list_index = meteor_step._tile_list_index
        local timing_index = meteor_step._timing_index
        local spawn_artifact = meteor_step._spawn_artifact

        frame_count = frame_count + 1
        meteor_step._frame_count = frame_count

        if frame_count == 10 then
            Resources.play_audio(create_audio)
        end

        -- 3マス前のタイルが存在しない場合、処理を終了 
        local mrs_target_x = meteor_step._user_x
        if user:facing() == Direction.Right then
            mrs_target_x = meteor_step._user_x + 3
        elseif user:facing() == Direction.Left then
            mrs_target_x = meteor_step._user_x - 3
        end
        local mrs_target_tile = Field.tile_at(mrs_target_x, meteor_step._user_y)
        if frame_count == 35 then
            if not mrs_target_tile then
                spawn_artifact:erase()
                user:reveal()
                meteor_step:complete_step()
                return
            end
        end
        -- Meteor攻撃の処理
        if meteor_checks < 5 and frame_count == meteor_spawn_timings[timing_index] then
            local destination_tile = tile_list[tile_list_index]
            if destination_tile then
                local meteor = create_meteor(user, props, destination_tile)
                Field.spawn(meteor, destination_tile)
            end
            tile_list_index = tile_list_index + 1
            if tile_list_index > #tile_list then
                tile_list_index = 1
            end
            meteor_checks = meteor_checks + 1
            timing_index = math.min(5, timing_index + 1)
            meteor_step._tile_list_index = tile_list_index
            meteor_step._timing_index = timing_index
            meteor_step._meteor_checks = meteor_checks
            if meteor_checks >= 5 then
                meteor_step._meteors_finished = true
            end
        end

        -- Meteor攻撃が完了したらstepを完了
        if meteor_step._meteors_finished and frame_count > meteor_spawn_timings[#meteor_spawn_timings] + 20 then
            spawn_artifact:erase()
            meteor_step:complete_step()
        end
    end
    
    ChipNaviLib.create_delay_step(action, 20)
    
    -- 4. animation state="MOON_TRANS"を20フレームループさせる
    local moon_trans_step = action:create_step()

    moon_trans_step.on_update_func = function()
        moon_trans_step.on_update_func = nil
        if moon and not moon:deleted() then
            moon:sprite():set_visible(true)
        end

        if moon and not moon:deleted() then
            local moon_animation = moon:animation()
            moon_animation:set_state("MOON_TRANS")
            moon_animation:set_playback(Playback.Loop)
            Resources.play_audio(spawn_audio)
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
        
        -- moon:current_tile()のxを赤側なら+3、青側なら-3したタイルに継続ダメージ攻撃を配置
            local moon_tile = moon and moon:current_tile() or user:current_tile()
            local target_x = moon_tile:x()
            local target_y = moon_tile:y()
            if user:team() == Team.Red then
                target_x = target_x + 3
            else
                target_x = target_x - 3
            end
            local beam_target_tile = Field.tile_at(target_x, target_y)
            if not beam_target_tile or beam_target_tile:is_edge() then
                beam_target_tile = user:current_tile():get_tile(user:facing(), 3)
            end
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
                        beam_hit_props.element = Element.Cursor
                        beam_attack:set_hit_props(beam_hit_props)
              
              -- 見えないように設定（攻撃判定のみ）
                        beam_attack:sprite():set_visible(false)
              
                        Field.spawn(beam_attack, beam_target_tile)
              
              -- Uninstall効果を適用
                        beam_attack.on_attack_func = function(self, other)
                            if not other:deleted() and Player.from(other) then
                  -- Uninstallステータスを適用
                                other:apply_status(Hit.Uninstall, 1)
                                other:boost_augment("BattleNetwork4.LaserMan.BusterDebuff", 1)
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
        
        if moon then
            moon:erase()
            moon = nil
        end
        cleanup_step:complete_step()
    end

    ChipNaviLib.create_delay_step(action, 30)

    -- mrs攻撃step
    local mrs_step = action:create_step()
    mrs_step.on_update_func = function()
        if not mrs_step._initialized then
            mrs_step._initialized = true
            mrs_step._wait_frames = 60
            mrs_step._mrs_attack_spawned = false

            -- 3マス前のタイルを再取得
            local mrs_target_x = nil
            local mrs_target_tile = nil
            if meteor_step._user_x and meteor_step._user_y then
                mrs_target_x = meteor_step._user_x
                if user:facing() == Direction.Right then
                    mrs_target_x = meteor_step._user_x + 3
                elseif user:facing() == Direction.Left then
                    mrs_target_x = meteor_step._user_x - 3
                end
                mrs_target_tile = Field.tile_at(mrs_target_x, meteor_step._user_y)
            end
            mrs_step._mrs_target_tile = mrs_target_tile

            if mrs_target_tile then
                local mrs_attack = create_mrs_attack(user, props, mrs_target_tile)
                Field.spawn(mrs_attack, mrs_target_tile)
                mrs_step._mrs_attack_spawned = true
            end
        end

        if mrs_step._mrs_attack_spawned then
            mrs_step._wait_frames = mrs_step._wait_frames - 1
            if mrs_step._wait_frames <= 0 then
                user:reveal()
                mrs_step:complete_step()
            end
        else
            -- 目標タイルがなければ即完了
            mrs_step:complete_step()
        end
    end
end
    return action
end