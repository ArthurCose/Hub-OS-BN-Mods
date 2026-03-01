local bn_assets_ring = require("Purin.Libraries")
local bn_assets = require("BattleNetwork.Assets")

local BUG_CURSE_TEXTURE = bn_assets_ring.load_texture("bug_curse.png")
local BUG_CURSE_ANIM_PATH = bn_assets_ring.fetch_animation_path("bug_curse.animation")
local BUG_POWER_AUDIO = bn_assets.load_audio("bug_power.ogg")

function card_init(actor, props)
	local action = Action.new(actor, "CHARACTER_IDLE")
	
	action:set_lockout(ActionLockout.new_sequence())
	
	action.on_execute_func = function(self, user)
		-- 相手チームの全ての敵キャラクターを取得
		local enemies = Field.find_characters(function(entity)
			return entity:team() ~= user:team()
		end)
		
		-- 敵がいない場合は即座に終了
		if #enemies == 0 then
			return
		end
		
		-- サウンドを再生（一度だけ）
		Resources.play_audio(BUG_POWER_AUDIO)
		
		-- 各敵の位置にヒットボックスを生成し、攻撃が当たったらバグを付与
		for i, enemy in ipairs(enemies) do
			local enemy_tile = enemy:current_tile()
			if enemy_tile then
				-- バグカースのアニメーションを敵の位置に表示
				local curse_fx = Artifact.new()
				curse_fx:set_texture(BUG_CURSE_TEXTURE)
				curse_fx:load_animation(BUG_CURSE_ANIM_PATH)
				
				local curse_anim = curse_fx:animation()
				curse_anim:set_state("DEFAULT")
				curse_anim:set_playback(Playback.Once)
				
				curse_anim:on_complete(function()
					curse_fx:erase()
				end)
				
				curse_fx:sprite():set_layer(-3)
				
				-- アニメーションの位置を30ピクセル上に
				curse_fx:set_offset(0, -30)
				
				Field.spawn(curse_fx, enemy_tile)
				
				-- ヒットボックスを生成
				local spell = Spell.new(user:team())
				spell:set_hit_props(
					HitProps.from_card(props, user:context())
				)
				
				-- 攻撃が当たったときの処理
				spell.on_attack_func = function(self, hit_entity)
					-- プレイヤーの敵にのみバグを付与
					if Player.from(hit_entity) then
						-- バグを最大レベルで付与
						hit_entity:boost_augment("BattleNetwork6.Bugs.BusterBug", 3)
						hit_entity:boost_augment("BattleNetwork.Bugs.EmotionFlicker", 1)
						hit_entity:boost_augment("BattleNetwork.Bugs.CustomDamageBug", 1)
						hit_entity:boost_augment("BattleNetwork4.Bugs.PanelBug", 3)
						hit_entity:boost_augment("BattleNetwork6.Bugs.BattleHPBug", 7)
						hit_entity:boost_augment("BattleNetwork6.Bugs.DamageHPBug", 3)
						hit_entity:boost_augment("BattleNetwork6.Bugs.CustomHPBug", 2)
						hit_entity:boost_augment("BattleNetwork6.Bugs.EmotionBug", 1)
					end
				end
				
				-- 次のフレームで攻撃して削除
				spell.on_update_func = function(self)
					self:attack_tile()
					self:erase()
				end
				
				Field.spawn(spell, enemy_tile)
			end
		end
		
		-- アニメーション表示後、固定で60フレーム待つ
		local wait_frames = 0
		local wait_step = action:create_step()
		wait_step.on_update_func = function()
			wait_frames = wait_frames + 1
			if wait_frames >= 60 then
				wait_step:complete_step()
			end
		end
	end
	
	return action
end
