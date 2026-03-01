---@type BattleNetwork6.Libraries.ChipNavi
local ChipNaviLib = require("BattleNetwork6.Libraries.ChipNavi")

---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local bn_assets_ring = require("Purin.Libraries")

local NAVI_TEXTURE = bn_assets_ring.load_texture("navi_videoman.png")
local NAVI_ANIM_PATH = bn_assets_ring.fetch_animation_path("navi_videoman.animation")

local ATTACK_AUDIO = bn_assets.load_audio("boomer.ogg")
local APPEAR_AUDIO = bn_assets.load_audio("appear.ogg")

-- アニメーションタイミング設定（フレーム数）
local TIMING = {
	IDLE = 30,              -- アイドル待機
	ATTACK_START = 12,      -- 攻撃開始アニメーション
	FIRST_HIT = 1,         -- 1回目の攻撃までの待機
	SECOND_HIT_DELAY = 20, -- 1回目と2回目の攻撃の間隔
	TAPE_SWITCH = 10,       -- 1つ目と2つ目のテープアタックの切り替え時間
	THIRD_HIT_DELAY = 1,   -- 2回目と3回目の攻撃の間隔
	FOURTH_HIT_DELAY = 20, -- 3回目と4回目の攻撃の間隔
	ATTACK_END = 19,       -- 4回目の攻撃後の待機
	BOOK_IDLE = 20,         -- 本召喚前のアイドル
	BOOK_START = 30,        -- 本召喚開始アニメーション
}

-- エリア返し攻撃の威力（一元管理）
local RECLAIM_DAMAGE = 20

---@param user Entity
---@param props CardProperties
---@return Action
function card_init(user, props)
	local action = Action.new(user, "CHARACTER_MOVE")

	local book_damage = 20
	for _, tag in ipairs(props.tags) do
		if tag == "BOOK_DAMAGE_40" then book_damage = 40 end
		if tag == "BOOK_DAMAGE_60" then book_damage = 60 end
	end

	if props.boosted_damage >= props.damage * 2 then book_damage = book_damage * 2 end

	action:override_animation_frames({ { 1, 2 }, { 2, 2 }, { 3, 2 } })

	action:set_lockout(ActionLockout.new_sequence())

	---@type Entity
	local navi
	---@type Animation
	local navi_animation
	---@type Sprite
	local whip
	---@type Animation
	local whip_animation
	local list_of_books = {}
	local deleted_books = {}

	local previously_visible = user:sprite():visible()
	local reclaim_tape = nil
	local reclaim_tape_animation = nil

	action.on_execute_func = function(self, user)
		previously_visible = user:sprite():visible()
		
		-- ダメージ設定
		local book_damage = props.damage

		local stolen_tiles = Field.find_tiles(function(tile)
			-- 元々自分のチームのタイルで、現在相手のチームに奪われている
			if tile:original_team() ~= user:team() or tile:team() == tile:original_team() then 
				return false 
			end
			return true
		end)

		local direction = user:facing()

		-- Setup the navi's sprite and animation.
		-- Done separately from the actual state and texture assignments for a reason.
		-- We need this to be accessible by other local functions down below.
		navi = Artifact.new(user:team())

		local navi_sprite = navi:sprite()
		navi_animation = navi:animation()

		navi:set_facing(direction)
		navi_sprite:set_texture(NAVI_TEXTURE)
		navi_animation:load(NAVI_ANIM_PATH)
		-- 初期状態を設定してすぐに適用（png全体が表示されるのを防ぐ）
		navi_animation:set_state("CHARACTER_IDLE_DEFAULT")
		navi_animation:apply(navi_sprite)
		navi:hide()  -- 最初は非表示

		local function spawn_highlight(tile, duration)
			if not tile then return nil end

			local highlight_spell = Spell.new(user:team())
			highlight_spell:set_tile_highlight(Highlight.Flash)
			highlight_spell:hide()
			
			local timer = duration
			highlight_spell.on_update_func = function(self)
				timer = timer - 1
				if timer <= 0 then
					self:erase()
				end
			end
			
			Field.spawn(highlight_spell, tile)
			return highlight_spell
		end

		local function spawn_hitbox(tile)
			if not tile then return end

			local spell = Spell.new(user:team())
			spell:set_hit_props(
				HitProps.from_card(props, user:context())
			)

			spell.on_update_func = function(self)
				self:attack_tile()
				self:erase()
			end

			Field.spawn(spell, tile)
		end

		-- 縦列攻撃用のスプライト（TAPE_ATTACK_RECLAIM表示用）
		local reclaim_tape = nil
		local reclaim_tape_animation = nil

		local spawn_tile = user:current_tile()
		
		-- use_upper: trueの場合、左上を基準とした2x2（1タイル下にずらした形）
		local function get_attack_tiles(use_upper)
			local tiles = {}
			local base_tile = spawn_tile:get_tile(navi:facing(), 2)
			
			if not base_tile then return tiles end
			
			if use_upper then
				-- 左上を基準とした2x2（下にずらした形）
				-- 左上
				table.insert(tiles, base_tile)
				-- 左下
				local tile_down = base_tile:get_tile(Direction.Down, 1)
				if tile_down then table.insert(tiles, tile_down) end
				-- 右上
				local tile_right = base_tile:get_tile(navi:facing(), 1)
				if tile_right then table.insert(tiles, tile_right) end
				-- 右下
				if tile_down then
					local tile_down_right = tile_down:get_tile(navi:facing(), 1)
					if tile_down_right then table.insert(tiles, tile_down_right) end
				end
			else
				-- 左下を基準とした2x2（元の位置）
				-- 左下
				table.insert(tiles, base_tile)
				-- 左上
				local tile_up = base_tile:get_tile(Direction.Up, 1)
				if tile_up then table.insert(tiles, tile_up) end
				-- 右下
				local tile_right = base_tile:get_tile(navi:facing(), 1)
				if tile_right then table.insert(tiles, tile_right) end
				-- 右上
				if tile_up then
					local tile_up_right = tile_up:get_tile(navi:facing(), 1)
					if tile_up_right then table.insert(tiles, tile_up_right) end
				end
			end
			
			return tiles
		end
		
		whip = navi:sprite():create_node()
		whip:set_texture(NAVI_TEXTURE)

		whip_animation = Animation.new(NAVI_ANIM_PATH)
		whip_animation:set_state("TAPE_ATTACK_DEFAULT")
		whip_animation:set_playback(Playback.Loop)
		whip_animation:apply(whip)
		
		whip:hide()
		
		-- Naviのアニメーション更新処理
		navi.on_update_func = function()
			-- whipのアニメーション更新
			if whip and whip:visible() then
				whip_animation:update()
				whip_animation:apply(whip)
			end
		end
		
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
					navi:reveal()  -- Naviを表示
					navi_animation:set_state("CHARACTER_IDLE_DEFAULT")
					navi_animation:set_playback(Playback.Loop)
					navi_animation:apply(navi_sprite)
					spawn_step:complete_step()
				end)
			end)
		end

		-- ステップ2: アイドル待機
		ChipNaviLib.create_delay_step(action, TIMING.IDLE)

		-- ステップ3: 攻撃開始アニメーション（TIMING.ATTACK_STARTフレーム表示）
		local attack_start_step = action:create_step()
		local attack_start_timer = 0
		local attack_anim_frozen = false
		attack_start_step.on_update_func = function()
			if attack_start_timer == 0 then
				navi_animation:set_state("CHARACTER_ATTACK_DEFAULT")
				navi_animation:set_playback(Playback.Once)
				navi_animation:apply(navi_sprite)
			end
			
			-- アニメーションが完了したら、最後のフレームで固定
			if navi_animation:completed() and not attack_anim_frozen then
				attack_anim_frozen = true
			end
			
			-- 固定されている場合、アニメーションの時間を最後のフレームに維持
			if attack_anim_frozen then
				-- CHARACTER_ATTACK_DEFAULTは2フレーム（各0.5秒 = 30ゲームフレーム）
				-- 最後のフレーム（2フレーム目）の開始時間 = 30ゲームフレーム
				navi_animation:sync_time(30)
			end
			
			attack_start_timer = attack_start_timer + 1
			
			if attack_start_timer >= TIMING.ATTACK_START then
				attack_start_step.on_update_func = nil
				attack_start_step:complete_step()
			end
		end

		-- ステップ4: 攻撃ループアニメーション開始 & 攻撃実行
		local attack_loop_step = action:create_step()
		attack_loop_step.on_update_func = function()
			attack_loop_step.on_update_func = nil
			
			navi_animation:set_state("CHARACTER_ATTACK_LOOP_DEFAULT")
			navi_animation:set_playback(Playback.Loop)
			
			-- TAPE攻撃の表示位置を計算
			local target_tile = spawn_tile:get_tile(navi:facing(), 2)
			if target_tile then
				local navi_pos = { x = spawn_tile:x(), y = spawn_tile:y() }
				local target_pos = { x = target_tile:x(), y = target_tile:y() }
				
				-- タイル位置の差分を計算（1タイル = 40px）
				local base_offset_x = (target_pos.x - navi_pos.x) * 40
				local base_offset_y = (target_pos.y - navi_pos.y) * 40 - 33  -- 33px上に移動
				
				-- 親スプライトの反転を考慮したオフセット調整
				local offset_x = base_offset_x
				local offset_y = base_offset_y
				
				if navi:facing() == Direction.Right then
					-- 右向き：そのまま + 正面方向に20px
					offset_x = base_offset_x + 20
				else
					-- 左向き：親が反転されるため、x座標を反転させる + 正面方向に20px
					offset_x = -base_offset_x + 20
				end
				
				whip:set_offset(offset_x, offset_y)
			end
			
			whip:reveal()
			
			-- 1回目の攻撃範囲のみハイライト（左下基準）
			local cached_attack_tiles = get_attack_tiles(false)
			for _, tile in ipairs(cached_attack_tiles) do
				spawn_highlight(tile, TIMING.FIRST_HIT + TIMING.SECOND_HIT_DELAY + 2)
			end
			
			attack_loop_step:complete_step()
		end

		-- ステップ5: 1フレーム後に1回目の攻撃
		ChipNaviLib.create_delay_step(action, TIMING.FIRST_HIT)
		
		local first_attack_step = action:create_step()
		first_attack_step.on_update_func = function()
			first_attack_step.on_update_func = nil
			
			Resources.play_audio(ATTACK_AUDIO)
			local cached_attack_tiles = get_attack_tiles(false)
			for _, tile in ipairs(cached_attack_tiles) do
				spawn_hitbox(tile)
			end
			
			first_attack_step:complete_step()
		end

		-- ステップ6: 20フレーム待機
		ChipNaviLib.create_delay_step(action, TIMING.SECOND_HIT_DELAY)

		-- ステップ7: 2回目の攻撃
		local second_attack_step = action:create_step()
		second_attack_step.on_update_func = function()
			second_attack_step.on_update_func = nil
			
			Resources.play_audio(ATTACK_AUDIO)
			local cached_attack_tiles = get_attack_tiles(false)
			for _, tile in ipairs(cached_attack_tiles) do
				spawn_hitbox(tile)
			end
			
			second_attack_step:complete_step()
		end

		-- ステップ8: テープアタック切り替え待機
		ChipNaviLib.create_delay_step(action, TIMING.TAPE_SWITCH)

		-- ステップ9: 2つ目のテープアタックに切り替え（35px下に移動）
		local tape_switch_step = action:create_step()
		tape_switch_step.on_update_func = function()
			tape_switch_step.on_update_func = nil
			
			-- TAPE攻撃の表示位置を再計算（35px下に移動）
			local target_tile = spawn_tile:get_tile(navi:facing(), 2)
			if target_tile then
				local navi_pos = { x = spawn_tile:x(), y = spawn_tile:y() }
				local target_pos = { x = target_tile:x(), y = target_tile:y() }
				
				-- タイル位置の差分を計算（1タイル = 40px）
				local base_offset_x = (target_pos.x - navi_pos.x) * 40
				local base_offset_y = (target_pos.y - navi_pos.y) * 40 - 8 -- 元は-35だったが、2つ目は+35下なので0
				
				-- 親スプライトの反転を考慮したオフセット調整
				local offset_x = base_offset_x
				local offset_y = base_offset_y
				
				if navi:facing() == Direction.Right then
					-- 右向き：そのまま + 正面方向に20px
					offset_x = base_offset_x + 20
				else
					-- 左向き：親が反転されるため、x座標を反転させる + 正面方向に20px
					offset_x = -base_offset_x + 20
				end
				
				whip:set_offset(offset_x, offset_y)
			end
			
			-- 2回目の攻撃範囲をハイライト（左上基準）
			local cached_attack_tiles_2 = get_attack_tiles(true)
			for _, tile in ipairs(cached_attack_tiles_2) do
				spawn_highlight(tile, TIMING.THIRD_HIT_DELAY + TIMING.FOURTH_HIT_DELAY + 2)
			end
			
			tape_switch_step:complete_step()
		end

		-- ステップ10: 3回目の攻撃までの待機
		ChipNaviLib.create_delay_step(action, TIMING.THIRD_HIT_DELAY)

		-- ステップ11: 3回目の攻撃（左上基準）
		local third_attack_step = action:create_step()
		third_attack_step.on_update_func = function()
			third_attack_step.on_update_func = nil
			
			Resources.play_audio(ATTACK_AUDIO)
			local cached_attack_tiles = get_attack_tiles(true)
			for _, tile in ipairs(cached_attack_tiles) do
				spawn_hitbox(tile)
			end
			
			third_attack_step:complete_step()
		end

		-- ステップ12: 4回目の攻撃までの待機
		ChipNaviLib.create_delay_step(action, TIMING.FOURTH_HIT_DELAY)

		-- ステップ13: 4回目の攻撃（左上基準）
		local fourth_attack_step = action:create_step()
		fourth_attack_step.on_update_func = function()
			fourth_attack_step.on_update_func = nil
			
			Resources.play_audio(ATTACK_AUDIO)
			local cached_attack_tiles = get_attack_tiles(true)
			for _, tile in ipairs(cached_attack_tiles) do
				spawn_hitbox(tile)
			end
			
			fourth_attack_step:complete_step()
		end

		-- ステップ14: 残りの待機
		ChipNaviLib.create_delay_step(action, TIMING.ATTACK_END)

		-- ステップ15: 攻撃終了 - ATTACK_LOOPに戻る
		local attack_end_step = action:create_step()
		attack_end_step.on_update_func = function()
			attack_end_step.on_update_func = nil
			
			navi_animation:set_state("CHARACTER_ATTACK_LOOP_DEFAULT")
			navi_animation:set_playback(Playback.Loop)
			whip:hide()
			
			attack_end_step:complete_step()
		end
		
		-- ATTACK_LOOPを6フレーム再生
		ChipNaviLib.create_delay_step(action, 6)
		
		-- IDLEに戻る
		local idle_return_step = action:create_step()
		idle_return_step.on_update_func = function()
			idle_return_step.on_update_func = nil
			
			-- stolen_tilesがある場合は本召喚フェーズへ
			if #stolen_tiles > 0 then
				navi_animation:set_state("CHARACTER_IDLE_RECLAIM")
			else
				navi_animation:set_state("CHARACTER_IDLE_DEFAULT")
			end
			navi_animation:set_playback(Playback.Loop)
			
			idle_return_step:complete_step()
		end
		
		-- IDLE状態で30フレーム待機
		ChipNaviLib.create_delay_step(action, 30)

		-- 本召喚フェーズ（stolen_tilesがある場合のみ実行）
		if #stolen_tiles > 0 then
			ChipNaviLib.create_delay_step(action, TIMING.BOOK_IDLE)

			local book_start_step = action:create_step()
			book_start_step.on_update_func = function()
				book_start_step.on_update_func = nil
				
				navi_animation:set_state("CHARACTER_ATTACK_RECLAIM")
				
				book_start_step:complete_step()
			end

			ChipNaviLib.create_delay_step(action, TIMING.BOOK_START)

			-- 縦列攻撃用の変数（ステップ外で宣言）
			local attack_tiles = {}
			local target_column = nil

			local book_spawn_step = action:create_step()
			book_spawn_step.on_update_func = function()
				book_spawn_step.on_update_func = nil  -- 1回のみ実行
				
				navi_animation:set_state("CHARACTER_ATTACK_LOOP_RECLAIM")
				navi_animation:set_playback(Playback.Loop)
				
				Resources.play_audio(APPEAR_AUDIO)
				
				-- 一番近い敵を探す
				local entity_list = Field.find_nearest_characters(user, function(e)
					return e:team() ~= user:team()
				end)
				
				local target = entity_list[1]
				
				if target then
					local target_tile = target:current_tile()
					target_column = target_tile:x()
					
					-- TAPE_ATTACK_RECLAIMのスプライトをy=1の位置に表示
					local display_tile = Field.tile_at(target_column, 1)
					
					if display_tile then
						-- スプライトノードとして作成
						reclaim_tape = navi:sprite():create_node()
						reclaim_tape:set_texture(NAVI_TEXTURE)
						
						reclaim_tape_animation = Animation.new(NAVI_ANIM_PATH)
						reclaim_tape_animation:set_state("TAPE_ATTACK_RECLAIM")
						reclaim_tape_animation:set_playback(Playback.Loop)  -- ループ設定
						reclaim_tape_animation:apply(reclaim_tape)
						
-- 表示位置を計算（y位置は常にy=2で使用した場合の位置に固定）
					local navi_pos_x = spawn_tile:x()
					local navi_pos_y = spawn_tile:y()
					local display_pos_x = target_column
					
					local offset_x = (display_pos_x - navi_pos_x) * 40
					-- y=2で使用した場合の位置を基準に、naviのy位置に応じて補正
					local offset_y = -60 + (2 - navi_pos_y) * 40
					
					-- 親スプライトの反転を考慮
					if navi:facing() == Direction.Left then
						offset_x = -offset_x
					end
					
					reclaim_tape:set_offset(offset_x, offset_y)
					reclaim_tape:reveal()
					
					-- 縦列全体（y=1,2,3）の攻撃タイルを取得
					for y = 1, 3 do
						local tile = Field.tile_at(target_column, y)
						if tile then
							table.insert(attack_tiles, tile)
						end
					end
				end
			end
			
			book_spawn_step:complete_step()
		end
			
			-- エリア返し攻撃ステップ（book_spawn_stepの外に配置）
			local stolen_count = #stolen_tiles
			local attack_timer = 0
			local attacks_done = 0
			local hide_tape_timer = 0
			local tape_hidden = false
			
			local reclaim_attack_step = action:create_step()
			reclaim_attack_step.on_update_func = function()
				-- アニメーション更新
				if reclaim_tape_animation and reclaim_tape then
					reclaim_tape_animation:update()
					reclaim_tape_animation:apply(reclaim_tape)
				end
				
				attack_timer = attack_timer + 1
				
				-- 10フレーム目、40フレーム目、70フレーム目...に攻撃
				if attack_timer == 10 + (attacks_done * 30) and attacks_done < stolen_count then
					-- 縦列全体に攻撃
					for _, tile in ipairs(attack_tiles) do
						local spell = Spell.new(user:team())
						-- エリア返し攻撃用のHitPropsを作成し、ROOTステータスを追加
						local reclaim_hit_props = HitProps.new(
							RECLAIM_DAMAGE,
							props.hit_flags | Hit.Root,  -- ROOTフラグを追加
							props.element,
							props.secondary_element,
							user:context(),
							Drag.None
						)
						-- 2秒間（120フレーム）のROOTステータスを設定
						reclaim_hit_props.status_durations[Hit.Root] = 120
						spell:set_hit_props(reclaim_hit_props)
						
						spell.on_update_func = function(self)
							self:attack_tile()
							self:erase()
						end
						
						Field.spawn(spell, tile)
					end
					
					attacks_done = attacks_done + 1
					
					-- 1回目の攻撃時にタイルを奪還
					if attacks_done == 1 then
						for _, tile in ipairs(stolen_tiles) do
							Field.reclaim_column(tile:x(), tile:original_team())
						end
					end
				end
				
				-- 全攻撃完了後の処理
				if attacks_done >= stolen_count then
					hide_tape_timer = hide_tape_timer + 1
					
					-- 最後の攻撃から30フレーム後にテープを消す
					if not tape_hidden and hide_tape_timer >= 30 then
						if reclaim_tape then
							reclaim_tape:hide()
						end
						tape_hidden = true
						hide_tape_timer = 0  -- タイマーをリセット
					end
					
					-- テープを消してから10フレーム待機後、退場処理開始
					if tape_hidden and hide_tape_timer >= 10 then
						reclaim_attack_step.on_update_func = nil
						reclaim_attack_step:complete_step()
					end
				end
			end
			
			-- VideoMan退場
			local navi_exit_step = action:create_step()
			navi_exit_step.on_update_func = function()
				navi_exit_step.on_update_func = nil
				
				ChipNaviLib.exit(navi, function()
					navi_exit_step:complete_step()
				end)
			end
			
			-- VideoMan退場後20フレーム待機
			ChipNaviLib.create_delay_step(action, 20)
			
			-- ユーザー再出現
			local user_enter_step = action:create_step()
			user_enter_step.on_update_func = function()
				user_enter_step.on_update_func = nil
				
				ChipNaviLib.enter(user, function()
					user_enter_step:complete_step()
				end)
			end
			
			-- ユーザー再出現後40フレーム待機
			ChipNaviLib.create_delay_step(action, 40)
	else
		-- エリア返し攻撃がない場合の退場処理
		-- VideoMan退場
		local navi_exit_step = action:create_step()
		navi_exit_step.on_update_func = function()
			navi_exit_step.on_update_func = nil
			
			ChipNaviLib.exit(navi, function()
				navi_exit_step:complete_step()
			end)
		end
		
		-- VideoMan退場後20フレーム待機
		ChipNaviLib.create_delay_step(action, 20)
		
		-- ユーザー再出現
		local user_enter_step = action:create_step()
		user_enter_step.on_update_func = function()
			user_enter_step.on_update_func = nil
			
			ChipNaviLib.enter(user, function()
				user_enter_step:complete_step()
			end)
		end
		
		-- ユーザー再出現後40フレーム待機
		ChipNaviLib.create_delay_step(action, 40)
	end  -- if #stolen_tiles > 0の閉じ括弧
end  -- action.on_execute_funcの閉じ括弧

	return action
end  -- card_init関数の閉じ括弧
