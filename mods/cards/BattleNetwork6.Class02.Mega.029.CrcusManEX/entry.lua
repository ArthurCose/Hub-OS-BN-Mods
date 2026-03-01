---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")

---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
local bn_assets_ring = require("Purin.Libraries")

local NAVI_TEXTURE = bn_assets_ring.load_texture("navi_crcusman.png")
local NAVI_ANIM_PATH = bn_assets_ring.fetch_animation_path("navi_crcusman.animation")

local APPEAR_AUDIO = bn_assets.load_audio("appear.ogg")
local CAGE_AUDIO = bn_assets.load_audio("circusman_cage.ogg")
local WHIP_ATTACK_AUDIO = bn_assets.load_audio("whip_attack.ogg")
local FIREBALL_AUDIO = bn_assets.load_audio("fireball.ogg")
local CLAP_AUDIO = bn_assets.load_audio("circusman_clap.ogg")

-- アニメーションタイミング設定（フレーム数）
local TIMING = {
	IDLE = 30,                    -- アイドル待機
	KEIJI_MOVE_DOWN = 20,         -- KEIJI降下時間
	KEIJI_WAIT_1 = 10,           -- 降下後の待機
	KEIJI_WAIT_2 = 20,           -- KEIJI_START再生後の待機
	KEIJI_WAIT_3 = 30,           -- KEIJI_ATTACK再生後の待機
	KEIJI_MOVE_UP = 20,           -- KEIJI上昇時間
	KEIJI_WAIT_4 = 20,            -- 上昇後の待機
}

-- FIA_RING攻撃設定
local RING_ATTACK = {
	COUNT = 3,                    -- 攻撃回数
	WHIP_TO_RING_DELAY = 10,      -- CHARACTER_WHIPからRINGを出すまでのフレーム
	RING_TO_TIGER_DELAY = 10,     -- RINGが出てからTIGERを出すまでのフレーム
	TIGER_SPEED = 4,             -- TIGERの速度（フレーム数/1タイル）
	ATTACK_INTERVAL = 0,        -- 各RING攻撃の間隔（フレーム）
}

-- HAND攻撃設定
local HAND_ATTACK = {
	HIGHLIGHT_DURATION = 20,      -- ハイライト表示時間（フレーム）
	HAND_UP_START_Y = 0,          -- HAND_UPの開始y座標
	HAND_DOWN_START_Y = 4,        -- HAND_DOWNの開始y座標
	HAND_TARGET_Y = 2,            -- HANDの目標y座標
	HAND_MOVE_SPEED = 1,        -- HANDの移動速度（タイル/フレーム）
	HAND_SPRITE_LAYER = -5,       -- HANDスプライトのレイヤー
	HAND_DISPLAY_TIME = 20,       -- HAND表示時間（到着後の待機フレーム）
	WAIT_AFTER_HAND = 30,         -- HAND非表示後の待機時間（フレーム）
}

-- 攻撃HitProps設定（一元管理）
local ATTACK_HIT_FLAGS = {
	KEIJI = Hit.Flinch | Hit.PierceInvis,    -- KEIJI攻撃のHitFlags
	TIGER = Hit.Flinch | Hit.Flash,          -- TIGER攻撃のHitFlags
	HAND = Hit.Flinch | Hit.Flash,           -- HAND攻撃のHitFlags
}

---@param user Entity
---@param props CardProperties
---@return Action
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_MOVE")

	action:override_animation_frames({ { 1, 2 }, { 2, 2 }, { 3, 2 } })

	action:set_lockout(ActionLockout.new_sequence())

	---@type Entity
	local navi
	---@type Animation
	local navi_animation
	---@type Sprite
	local navi_sprite
	---@type Sprite
	local keiji_sprite
	---@type Animation
	local keiji_animation

	action.on_execute_func = function(self, user)
		local direction = user:facing()
		local spawn_tile = user:current_tile()
		
		-- 攻撃タイプを判定
		local attack_type = nil -- "KEIJI", "FIA_RING", "OTHER"
		local target_tile = nil
		local ring_spawn_tile = nil
		
		-- 優先度1: 3マス前に敵がいるかチェック（KEIJI攻撃）
		local tile_3_ahead = spawn_tile:get_tile(direction, 3)
		if tile_3_ahead then
			local enemies = tile_3_ahead:find_characters(function(e)
				return e:team() ~= user:team()
			end)
			if #enemies > 0 then
				attack_type = "KEIJI"
				target_tile = tile_3_ahead
			end
		end
		
		-- 優先度2: 同じ横列に敵がいるかチェック（FIA_RING攻撃）
		if not attack_type then
			-- 同じ横列の全タイルを確認
			local same_row_enemies = Field.find_characters(function(e)
				if e:team() == user:team() then return false end
				local e_tile = e:current_tile()
				if not e_tile then return false end
				return e_tile:y() == spawn_tile:y()
				end)
			
			if #same_row_enemies > 0 then
				-- 最も近い敵の位置を取得
				local nearest_enemy = same_row_enemies[1]
				local enemy_tile = nearest_enemy:current_tile()
				
				if enemy_tile then
					-- サーカスマンから敵までの距離を計算（敵の1マス手前まで）
					local max_distance = math.abs(enemy_tile:x() - spawn_tile:x()) - 1
					
					-- サーカスマンの目の前から敵の目の前まで探す
					for distance = 1, max_distance do
						local test_tile = spawn_tile:get_tile(direction, distance)
						if test_tile and not test_tile:is_edge() and test_tile:is_walkable() then
							-- 置物がないかチェック
							local obstacles = test_tile:find_obstacles(function() return true end)
							if #obstacles == 0 and test_tile:is_shareable({}) then
								ring_spawn_tile = test_tile
								attack_type = "FIA_RING"
								break
							end
						end
					end
				end
			end
		end
		
		-- 優先度3: その他の攻撃（後で実装）
		if not attack_type then
			attack_type = "OTHER"
		end
		
		-- サーカスマン（Navi）をセットアップ
		navi = Artifact.new(user:team())
		navi_sprite = navi:sprite()
		navi_animation = navi:animation()

		navi:set_facing(direction)
		navi_sprite:set_texture(NAVI_TEXTURE)
		navi_animation:load(NAVI_ANIM_PATH)
		navi_animation:set_state("CHARACTER_IDLE")
		navi_animation:apply(navi_sprite)
		navi:hide()
		
		-- NaviをFieldにスポーン
		Field.spawn(navi, spawn_tile)

		-- ステップ1: Naviを出現させる
		local spawn_step = action:create_step()
		spawn_step.on_update_func = function()
			spawn_step.on_update_func = nil
			
			ChipNaviLib.exit(user, function()
				ChipNaviLib.delay_for_swap(function()
					if not navi:current_tile():is_walkable() then
						ChipNaviLib.enter(user, function()
							action:end_action()
						end)
						return
					end
					
					Resources.play_audio(APPEAR_AUDIO)
					-- reveal()前にアニメーションを適用
					navi_animation:set_state("CHARACTER_IDLE")
					navi_animation:set_playback(Playback.Loop)
					navi_animation:apply(navi_sprite)
					navi:reveal()
					spawn_step:complete_step()
				end)
			end)
		end

		-- ステップ2: アイドル待機
		ChipNaviLib.create_delay_step(action, TIMING.IDLE)
		
		-- 攻撃タイプ別の処理分岐
		if attack_type == "KEIJI" then
			-- ========== KEIJI攻撃 ==========
		keiji_sprite = navi_sprite:create_node()
		keiji_sprite:set_texture(NAVI_TEXTURE)
		keiji_sprite:set_layer(-500)
		
		keiji_animation = Animation.new(NAVI_ANIM_PATH)
		keiji_animation:load(NAVI_ANIM_PATH)
		keiji_animation:set_state("KEIJI")
		keiji_animation:apply(keiji_sprite)
		
		-- 3マス前の位置を計算（target_tileはhas_enemyがtrueなので必ず存在）
		if not target_tile then
			-- 念のための安全チェック（通常ここには到達しない）
			action:end_action()
			return
		end
		
		-- 位置の計算
		local target_x = (target_tile:x() - spawn_tile:x()) * 40
		local target_y = (target_tile:y() - spawn_tile:y()) * 40
		local start_y = -200 -- 画面外上部から開始
		
		-- 親スプライトの反転を考慮
		if navi:facing() == Direction.Left then
			target_x = -target_x
		end
		
		keiji_sprite:hide()
		
		-- Naviのアニメーション更新処理
		navi.on_update_func = function()
			if navi_animation then
				navi_animation:update()
				navi_animation:apply(navi_sprite)
			end
			if keiji_animation then
				keiji_animation:update()
				keiji_animation:apply(keiji_sprite)
			end
		end
		
		-- ステップ3: KEIJIで降下開始
		local keiji_descend_step = action:create_step()
		local descend_timer = 0
		keiji_descend_step.on_update_func = function()
			if descend_timer == 0 then
				keiji_sprite:reveal()
				-- サーカスマン本体のアニメーションをCHARACTER_KEIJIに変更
				navi_animation:set_state("CHARACTER_KEIJI")
				navi_animation:set_playback(Playback.Once)
				navi_animation:apply(navi_sprite)
			end
			
			descend_timer = descend_timer + 1
			local progress = descend_timer / TIMING.KEIJI_MOVE_DOWN
			if progress > 1 then progress = 1 end
			
			-- 線形補間で降下
			local current_y = start_y + (target_y - start_y) * progress
			keiji_sprite:set_offset(target_x, current_y)
			
			if descend_timer >= TIMING.KEIJI_MOVE_DOWN then
				keiji_descend_step.on_update_func = nil
				keiji_sprite:set_offset(target_x, target_y)
				
				-- KEIJIが到着：音声再生と画面揺らし
				Resources.play_audio(CAGE_AUDIO)
				Resources.play_audio(CAGE_AUDIO)
				Field.shake(10, 20)
				
				keiji_descend_step:complete_step()
			end
		end
		
		-- ステップ4: 降下後20フレーム待機
		ChipNaviLib.create_delay_step(action, TIMING.KEIJI_WAIT_1)
		
		-- ステップ5: KEIJI_STARTアニメーション再生（1回のみ）
		local keiji_start_anim_step = action:create_step()
		local keiji_start_init = false
		keiji_start_anim_step.on_update_func = function()
			if not keiji_start_init then
				keiji_start_init = true
				
				-- 現在の位置を保存
				local current_offset = keiji_sprite:offset()
				
				-- KEIJI_STARTに切り替え
				keiji_animation:set_state("KEIJI_START")
				keiji_animation:set_playback(Playback.Once)
				keiji_animation:apply(keiji_sprite)
				
				-- 位置を元に戻す
				keiji_sprite:set_offset(current_offset.x, current_offset.y)
				
				keiji_animation:on_complete(function()
					keiji_start_anim_step.on_update_func = nil
					keiji_start_anim_step:complete_step()
				end)
			end
		end
		
		-- ステップ6: KEIJI_START再生後20フレーム待機
		ChipNaviLib.create_delay_step(action, TIMING.KEIJI_WAIT_2)
		
		-- ステップ7: KEIJI_ATTACKアニメーション再生（1回のみ）+ 6回攻撃
		local keiji_attack_step = action:create_step()
		local keiji_attack_init = false
		local keiji_attack_timer = 0
		local attack_frames = {1, 11, 21, 31, 41, 51} -- 攻撃フレーム
		local attack_index = 1
		
		keiji_attack_step.on_update_func = function()
			if not keiji_attack_init then
				keiji_attack_init = true
				
				-- 現在の位置を保存
				local current_offset = keiji_sprite:offset()
				
				-- KEIJI_ATTACKに切り替え
				keiji_animation:set_state("KEIJI_ATTACK")
				keiji_animation:set_playback(Playback.Once)
				keiji_animation:apply(keiji_sprite)
				
				-- 位置を元に戻す
				keiji_sprite:set_offset(current_offset.x, current_offset.y)
				
				keiji_animation:on_complete(function()
					keiji_attack_step.on_update_func = nil
					keiji_attack_step:complete_step()
				end)
			end
			
			-- フレームカウンターを進める
			keiji_attack_timer = keiji_attack_timer + 1
			
			-- 攻撃タイミングチェック
			if attack_index <= #attack_frames and keiji_attack_timer == attack_frames[attack_index] then
				-- 攻撃判定を作成
				local spell = Spell.new(user:team())
				spell:set_hit_props(
					HitProps.new(
						props.damage,
						ATTACK_HIT_FLAGS.KEIJI,
						props.element,
						props.secondary_element,
						user:context()
					)
				)
				
				-- 攻撃対象のタイルに配置
				if target_tile then
					Field.spawn(spell, target_tile)
					spell:attack_tile()
					spell:erase() -- 攻撃後すぐに削除
				end
				
				attack_index = attack_index + 1
			end
		end
		
		-- ステップ8: KEIJI_ATTACK再生後20フレーム待機
		ChipNaviLib.create_delay_step(action, TIMING.KEIJI_WAIT_3)
		
		-- ステップ9: KEIJIステートに戻す
		local keiji_reset_step = action:create_step()
		local keiji_reset_init = false
		keiji_reset_step.on_update_func = function()
			if not keiji_reset_init then
				keiji_reset_init = true
				
				-- 現在の位置を保存
				local current_offset = keiji_sprite:offset()
				
				-- KEIJIステートに戻す
				keiji_animation:set_state("KEIJI")
				keiji_animation:apply(keiji_sprite)
				
				-- 位置を元に戻す
				keiji_sprite:set_offset(current_offset.x, current_offset.y)
				
				keiji_reset_step.on_update_func = nil
				keiji_reset_step:complete_step()
			end
		end
		
		-- ステップ10: KEIJI上昇
		local keiji_ascend_step = action:create_step()
		local ascend_timer = 0
		keiji_ascend_step.on_update_func = function()
			ascend_timer = ascend_timer + 1
			local progress = ascend_timer / TIMING.KEIJI_MOVE_UP
			if progress > 1 then progress = 1 end
			
			-- 線形補間で上昇
			local current_y = target_y + (start_y - target_y) * progress
			keiji_sprite:set_offset(target_x, current_y)
			
			if ascend_timer >= TIMING.KEIJI_MOVE_UP then
				keiji_ascend_step.on_update_func = nil
				keiji_sprite:hide()
				keiji_ascend_step:complete_step()
			end
		end
		
		-- ステップ11: 上昇後20フレーム待機
		ChipNaviLib.create_delay_step(action, TIMING.KEIJI_WAIT_4)
		
		-- ステップ12: サーカスマン退場
		local navi_exit_step = action:create_step()
		navi_exit_step.on_update_func = function()
			navi_exit_step.on_update_func = nil
			
			ChipNaviLib.exit(navi, function()
				navi_exit_step:complete_step()
			end)
		end
		
		ChipNaviLib.create_delay_step(action, 20)
		
		-- ステップ8: ユーザー再出現
		local user_enter_step = action:create_step()
		user_enter_step.on_update_func = function()
			user_enter_step.on_update_func = nil
			
			ChipNaviLib.enter(user, function()
				user_enter_step:complete_step()
			end)
		end
		
		ChipNaviLib.create_delay_step(action, 40)
		
		elseif attack_type == "FIA_RING" then
			-- ========== FIA_RING攻撃 ==========
			
			-- FIA_RINGスプライトとアニメーションの変数を定義
			local ring_sprite = nil
			local ring_animation = nil
			local ring_x = 0
			local ring_y = 0
			
			-- FIA_RINGの位置計算
			if not ring_spawn_tile then
				-- RINGを出せない場合、サーカスマンを退場させてユーザーを再出現させる
				local navi_exit_step = action:create_step()
				navi_exit_step.on_update_func = function()
					navi_exit_step.on_update_func = nil
					
					ChipNaviLib.exit(navi, function()
						navi_exit_step:complete_step()
					end)
				end
				
				ChipNaviLib.create_delay_step(action, 20)
				
				local user_enter_step = action:create_step()
				user_enter_step.on_update_func = function()
					user_enter_step.on_update_func = nil
					
					ChipNaviLib.enter(user, function()
						user_enter_step:complete_step()
					end)
				end
				
				ChipNaviLib.create_delay_step(action, 40)
			else
				-- RINGを出せる場合、通常のRING攻撃を実行
				ring_x = (ring_spawn_tile:x() - spawn_tile:x()) * 40
				ring_y = (ring_spawn_tile:y() - spawn_tile:y()) * 40
				
				if navi:facing() == Direction.Left then
					ring_x = -ring_x
				end
				
				-- RING攻撃を作成する関数
				local function create_ring_attack(attack_index)
					-- ステップ: CHARACTER_WHIPアニメーションに変更してWHIP効果音を再生
					local whip_anim_step = action:create_step()
					whip_anim_step.on_update_func = function()
						whip_anim_step.on_update_func = nil
						
						-- CHARACTER_WHIPアニメーションに変更
						navi_animation:set_state("CHARACTER_WHIP")
						navi_animation:set_playback(Playback.Once)
						navi_animation:apply(navi_sprite)
						
						-- whip_attack.oggを再生
						Resources.play_audio(WHIP_ATTACK_AUDIO)
						
						-- FIA_RINGスプライトの作成（初回のみ）
						if attack_index == 1 then
							ring_sprite = navi_sprite:create_node()
							ring_sprite:set_texture(NAVI_TEXTURE)
							ring_sprite:set_layer(-3)
							
							ring_animation = Animation.new(NAVI_ANIM_PATH)
							ring_animation:load(NAVI_ANIM_PATH)
							ring_animation:set_state("FIA_RING")
							ring_animation:set_playback(Playback.Loop)
							ring_animation:apply(ring_sprite)
							ring_sprite:hide()
							
							-- Naviのアニメーション更新処理
							navi.on_update_func = function()
								if ring_animation then
									ring_animation:update()
									ring_animation:apply(ring_sprite)
								end
							end
						end
						
						whip_anim_step:complete_step()
					end
					
					-- ステップ: CHARACTER_WHIPからRINGを出すまで待機
					local whip_wait_step = action:create_step()
					local whip_wait_timer = 0
					whip_wait_step.on_update_func = function()
						whip_wait_timer = whip_wait_timer + 1
						if whip_wait_timer >= RING_ATTACK.WHIP_TO_RING_DELAY then
							whip_wait_step.on_update_func = nil
							if ring_sprite then
								ring_sprite:reveal()
								ring_sprite:set_offset(ring_x, ring_y)
							end
							whip_wait_step:complete_step()
						end
					end
					
					-- ステップ: RINGが出てからTIGERを出すまで待機
					if RING_ATTACK.RING_TO_TIGER_DELAY > 0 then
						ChipNaviLib.create_delay_step(action, RING_ATTACK.RING_TO_TIGER_DELAY)
					end
					
					-- ステップ: FIA_TIGERを飛ばす
					local tiger_step = action:create_step()
					local tiger_deleted = false
					
					tiger_step.on_update_func = function()
						if tiger_deleted then return end
						
						tiger_step.on_update_func = nil
						
						-- FIA_TIGERスペルを作成
						local tiger = Spell.new(user:team())
						local tiger_sprite = tiger:sprite()
						local tiger_animation = tiger:animation()
						
						tiger_sprite:set_texture(NAVI_TEXTURE)
						tiger_sprite:set_layer(-2)
						tiger_animation:load(NAVI_ANIM_PATH)
						tiger_animation:set_state("FIA_TIGER")
						tiger_animation:set_playback(Playback.Loop)
						tiger_animation:apply(tiger_sprite)
						
						-- HitPropsを設定
						tiger:set_hit_props(
							HitProps.new(
								props.damage,
								ATTACK_HIT_FLAGS.TIGER,
								props.element,
								props.secondary_element,
								user:context()
							)
						)
						
						-- fireball.oggを再生
						Resources.play_audio(FIREBALL_AUDIO)
						
						-- FIA_RINGの位置からスポーン
						Field.spawn(tiger, ring_spawn_tile)
						
						tiger.on_update_func = function(self)
							-- 現在のタイルを攻撃
							local tile = self:current_tile()
							if tile then
								tile:attack_entities(self)
							end
							
							-- 移動中は次の処理をスキップ
							if self:is_moving() then
								return
							end
							
							-- 次の移動先を決定
							local next_tile = self:get_tile(direction, 1)
							
							-- エッジタイルまたはタイルが存在しない場合は削除
							if not next_tile or next_tile:is_edge() then
								self:erase()
								tiger_deleted = true
								tiger_step:complete_step()
								return
							end
							
							-- 次のタイルへなめらかに移動
							self:slide(next_tile, RING_ATTACK.TIGER_SPEED)
						end
						
						tiger.on_collision_func = function(self)
							self:erase()
							tiger_deleted = true
							tiger_step:complete_step()
						end
					end
					
					-- ステップ: RINGを非表示にする
					local cleanup_step = action:create_step()
					cleanup_step.on_update_func = function()
						cleanup_step.on_update_func = nil
						
						if ring_sprite then
							ring_sprite:hide()
						end
						
						-- IDLEアニメーションに戻す
						navi_animation:set_state("CHARACTER_IDLE")
						navi_animation:set_playback(Playback.Loop)
						navi_animation:apply(navi_sprite)
						
						cleanup_step:complete_step()
					end
					
					-- 攻撃間隔を空ける（最後の攻撃以外）
					if attack_index < RING_ATTACK.COUNT then
						ChipNaviLib.create_delay_step(action, RING_ATTACK.ATTACK_INTERVAL)
					end
				end
				
				-- RING攻撃を指定回数繰り返す
				for i = 1, RING_ATTACK.COUNT do
					create_ring_attack(i)
				end
				
				-- ステップ: 最終待機
				ChipNaviLib.create_delay_step(action, 30)
				
				-- ステップ: サーカスマン退場
				local navi_exit_step = action:create_step()
				navi_exit_step.on_update_func = function()
					navi_exit_step.on_update_func = nil
					
					ChipNaviLib.exit(navi, function()
						navi_exit_step:complete_step()
					end)
				end
				
				ChipNaviLib.create_delay_step(action, 20)
				
				-- ステップ: ユーザー再出現
				local user_enter_step = action:create_step()
				user_enter_step.on_update_func = function()
					user_enter_step.on_update_func = nil
					
					ChipNaviLib.enter(user, function()
						user_enter_step:complete_step()
					end)
				end
				
				ChipNaviLib.create_delay_step(action, 40)
			end -- if not ring_spawn_tile の終わり

else
	-- ========== 第三の攻撃（その他の場合） ==========
	
	-- 自分の進行方向にx座標が自分に最も近い敵を見つける
	local target_enemy = nil
	local min_distance = 999
	
	local enemies = Field.find_characters(function(e)
		if e:team() == user:team() or not e:hittable() then
			return false
		end
		
		local enemy_tile = e:current_tile()
		if not enemy_tile then
			return false
		end
		
		local user_x = spawn_tile:x()
		local enemy_x = enemy_tile:x()
		
		-- 進行方向に応じて前方にいる敵のみをチェック
		if user:facing() == Direction.Right then
			if enemy_x <= user_x then
				return false
			end
		else -- Direction.Left
			if enemy_x >= user_x then
				return false
			end
		end
		
		return true
	end)
	
	-- 最も近い敵を見つける
	for _, enemy in ipairs(enemies) do
		local enemy_tile = enemy:current_tile()
		local distance = math.abs(enemy_tile:x() - spawn_tile:x())
		if distance < min_distance then
			min_distance = distance
			target_enemy = enemy
		end
	end
	
	-- 敵が見つからない場合は退場処理
	if not target_enemy then
		local navi_exit_step = action:create_step()
		navi_exit_step.on_update_func = function()
			navi_exit_step.on_update_func = nil
			
			ChipNaviLib.exit(navi, function()
				navi_exit_step:complete_step()
			end)
		end
		
		ChipNaviLib.create_delay_step(action, 20)
		
		local user_enter_step = action:create_step()
		user_enter_step.on_update_func = function()
			user_enter_step.on_update_func = nil
			
			ChipNaviLib.enter(user, function()
				user_enter_step:complete_step()
			end)
		end
		
		ChipNaviLib.create_delay_step(action, 40)
	else
		-- 攻撃範囲の3タイル（敵のx座標のy=1,2,3）を取得
		local target_x = target_enemy:current_tile():x()
		local attack_tiles = {}
		
		for y = 1, 3 do
			local tile = Field.tile_at(target_x, y)
			if tile then
				table.insert(attack_tiles, tile)
			end
		end
		
		-- 攻撃範囲が取得できない場合は退場処理
		if #attack_tiles == 0 then
			local navi_exit_step = action:create_step()
			navi_exit_step.on_update_func = function()
				navi_exit_step.on_update_func = nil
				
				ChipNaviLib.exit(navi, function()
					navi_exit_step:complete_step()
				end)
			end
			
			ChipNaviLib.create_delay_step(action, 20)
			
			local user_enter_step = action:create_step()
			user_enter_step.on_update_func = function()
				user_enter_step.on_update_func = nil
				
				ChipNaviLib.enter(user, function()
					user_enter_step:complete_step()
				end)
			end
			
			ChipNaviLib.create_delay_step(action, 40)
		else
			-- ステップ1: 攻撃範囲を20フレームハイライト表示
			local highlight_step = action:create_step()
			local highlight_timer = 0
			highlight_step.on_update_func = function()
				-- 毎フレームハイライトを再設定（点滅させ続ける）
				for _, tile in ipairs(attack_tiles) do
					tile:set_highlight(Highlight.Flash)
				end
				
				highlight_timer = highlight_timer + 1
				
				if highlight_timer >= HAND_ATTACK.HIGHLIGHT_DURATION then
					-- ハイライト削除
					for _, tile in ipairs(attack_tiles) do
						tile:set_highlight(Highlight.None)
					end
					highlight_step.on_update_func = nil
					highlight_step:complete_step()
				end
			end
			
			-- ステップ2: HANDスプライトを作成して移動
			local hand_move_step = action:create_step()
			
			-- HANDエンティティ（Bladiaと同じ方式：独立したエンティティとして作成）
			local hand_up_entity = nil
			local hand_down_entity = nil
			
			local hand_up_y = HAND_ATTACK.HAND_UP_START_Y
			local hand_down_y = HAND_ATTACK.HAND_DOWN_START_Y
			local hands_arrived = false
			local wait_after_arrival = 0
			local hands_deleted = false  -- 削除済みフラグ
			
			hand_move_step.on_update_func = function()
				if not hand_up_entity then
					-- HAND_UPエンティティの作成（独立したArtifact）
					hand_up_entity = Artifact.new(user:team())
					hand_up_entity:set_texture(NAVI_TEXTURE)
					hand_up_entity:set_facing(user:facing())
					hand_up_entity:ignore_hole_tiles(true)
					hand_up_entity:ignore_negative_tile_effects(true)
					
					local hand_up_sprite = hand_up_entity:sprite()
					hand_up_sprite:set_layer(HAND_ATTACK.HAND_SPRITE_LAYER)
					
					local hand_up_animation = hand_up_entity:animation()
					hand_up_animation:load(NAVI_ANIM_PATH)
					hand_up_animation:set_state("HAND_UP")
					hand_up_animation:set_playback(Playback.Loop)
					
					hand_up_entity.on_update_func = function()
						hand_up_animation:update()
						hand_up_animation:apply(hand_up_sprite)
					end
					
					-- 絶対座標y=0のタイルにスポーン（Bladiaと同じ方式）
					local hand_up_tile = Field.tile_at(target_x, hand_up_y)
					if hand_up_tile then
						Field.spawn(hand_up_entity, hand_up_tile)
					end
					
					-- HAND_DOWNエンティティの作成（独立したArtifact）
					hand_down_entity = Artifact.new(user:team())
					hand_down_entity:set_texture(NAVI_TEXTURE)
					hand_down_entity:set_facing(user:facing())
					hand_down_entity:ignore_hole_tiles(true)
					hand_down_entity:ignore_negative_tile_effects(true)
					
					local hand_down_sprite = hand_down_entity:sprite()
					hand_down_sprite:set_layer(HAND_ATTACK.HAND_SPRITE_LAYER)
					
					local hand_down_animation = hand_down_entity:animation()
					hand_down_animation:load(NAVI_ANIM_PATH)
					hand_down_animation:set_state("HAND_DOWN")
					hand_down_animation:set_playback(Playback.Loop)
					
					hand_down_entity.on_update_func = function()
						hand_down_animation:update()
						hand_down_animation:apply(hand_down_sprite)
					end
					
					-- 絶対座標y=4のタイルにスポーン（Bladiaと同じ方式）
					local hand_down_tile = Field.tile_at(target_x, hand_down_y)
					if hand_down_tile then
						Field.spawn(hand_down_entity, hand_down_tile)
					end
				end -- hand_up_entity作成ブロックの終わり
				
				if not hands_arrived then
					-- HANDを移動
					if hand_up_y < HAND_ATTACK.HAND_TARGET_Y then
						hand_up_y = math.min(hand_up_y + HAND_ATTACK.HAND_MOVE_SPEED, HAND_ATTACK.HAND_TARGET_Y)
						local new_tile = Field.tile_at(target_x, hand_up_y)
						if new_tile and hand_up_entity then
							hand_up_entity:teleport(new_tile)
						end
					end
					
					if hand_down_y > HAND_ATTACK.HAND_TARGET_Y then
						hand_down_y = math.max(hand_down_y - HAND_ATTACK.HAND_MOVE_SPEED, HAND_ATTACK.HAND_TARGET_Y)
						local new_tile = Field.tile_at(target_x, hand_down_y)
						if new_tile and hand_down_entity then
							hand_down_entity:teleport(new_tile)
						end
					end
					
					-- 両方がy=2に到着したかチェック
					if hand_up_y >= HAND_ATTACK.HAND_TARGET_Y and hand_down_y <= HAND_ATTACK.HAND_TARGET_Y then
						hands_arrived = true
						
						-- clap音再生
						Resources.play_audio(CLAP_AUDIO)
						Resources.play_audio(CLAP_AUDIO)
						Resources.play_audio(CLAP_AUDIO)
						
						-- 攻撃処理
						for _, tile in ipairs(attack_tiles) do
							local spell = Spell.new(user:team())
							spell:set_hit_props(
								HitProps.new(
									props.damage,
									ATTACK_HIT_FLAGS.HAND,
									props.element,
									props.secondary_element,
									user:context()
								)
							)
							spell:hide()
							
							Field.spawn(spell, tile)
							
							spell.on_update_func = function()
								spell:attack_tile()
								spell:erase()
							end
						end
					end
				else
					-- 到着後の待機
					wait_after_arrival = wait_after_arrival + 1
					
					if wait_after_arrival >= HAND_ATTACK.HAND_DISPLAY_TIME and not hands_deleted then
						hands_deleted = true
						hand_move_step.on_update_func = nil
						
						-- HANDを削除
						if hand_up_entity and not hand_up_entity:will_erase_eof() then
							hand_up_entity:erase()
						end
						if hand_down_entity and not hand_down_entity:will_erase_eof() then
							hand_down_entity:erase()
						end
						
						hand_move_step:complete_step()
					end
				end
			end
			
			-- ステップ3: 30フレーム待機
			ChipNaviLib.create_delay_step(action, HAND_ATTACK.WAIT_AFTER_HAND)
			
			-- ステップ4: サーカスマン退場
			local navi_exit_step = action:create_step()
			navi_exit_step.on_update_func = function()
				navi_exit_step.on_update_func = nil
				
				ChipNaviLib.exit(navi, function()
					navi_exit_step:complete_step()
				end)
			end
			
			ChipNaviLib.create_delay_step(action, 20)
			
			-- ステップ5: ユーザー再出現
			local user_enter_step = action:create_step()
			user_enter_step.on_update_func = function()
				user_enter_step.on_update_func = nil
				
				ChipNaviLib.enter(user, function()
					user_enter_step:complete_step()
				end)
			end
			
			ChipNaviLib.create_delay_step(action, 40)
		end
	end
end -- attack_type の分岐終わり
	
end -- action.on_execute_func の終わり

return action
end