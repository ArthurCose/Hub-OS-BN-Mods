local bn_assets = require("BattleNetwork.Assets")

---@type SwordLib
local SwordLib = require("dev.konstinople.library.sword")

local sword = SwordLib.new_sword()
sword:set_default_blade_texture(bn_assets.load_texture("sword_blades.png"))
sword:set_default_blade_animation_path(bn_assets.fetch_animation_path("sword_blades.animation"))

local SLASH_TEXTURE = bn_assets.load_texture("cust_swrd.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("cust_swrd.animation")
local AUDIO = bn_assets.load_audio("sword.ogg")

---@param user Entity
function card_dynamic_damage(user)
	-- データポイント: [フレーム, 攻撃力]
	local damage_curve = {
		{0, 10},
		{60, 20},
		{118, 30},
		{136, 40},
		{146, 50},
		{156, 60},
		{166, 70},
		{176, 80},
		{186, 90},
		{196, 100},
		{206, 110},
		{216, 120},
		{234, 170},
		{256, 256}
	}
	
	-- カスタムゲージの進捗度を取得（0-1）
	local progress = TurnGauge.progress()
	
	-- カスタムゲージが満タンの場合は攻撃力10にリセット
	if progress >= 1.0 then
		return 10
	end
	
	-- 進捗度を256フレームベースの位置に正規化
	local normalized_time = progress * 256
	
	-- 適切な2つのデータポイント間で線形補間
	for i = 1, #damage_curve - 1 do
		local point1 = damage_curve[i]
		local point2 = damage_curve[i + 1]
		
		if normalized_time >= point1[1] and normalized_time <= point2[1] then
			-- 線形補間で中間値を計算
			local t = (normalized_time - point1[1]) / (point2[1] - point1[1])
			local damage = point1[2] + (point2[2] - point1[2]) * t
			return math.floor(damage)
		end
	end
	
	-- フォールバック（理論上は到達しない）
	return 10
end

---@param user Entity
local function create_spell(user, props, x_offset, y_offset)
	local h_tile = user:get_tile(user:facing(), x_offset)
	if not h_tile then return end
	local tile = h_tile:get_tile(Direction.Down, y_offset)

	if not tile then
		return
	end

	local spell = Spell.new(user:team())
	spell:set_facing(user:facing())
	spell:set_hit_props(
		HitProps.from_card(
			props,
			user:context(),
			Drag.None
		)
	)

	spell.on_update_func = function()
		spell:attack_tile()
		spell:erase()
	end

	Field.spawn(spell, tile)
end

---@param user Entity
local function spawn_artifact(user, state)
	local tile = user:get_tile(user:facing(), 1)
	if not tile then return end

	-- using spell to avoid weird time freeze quirks
	local fx = Spell.new()
	fx:set_facing(user:facing())
	local anim = fx:animation()
	fx:set_texture(SLASH_TEXTURE)
	anim:load(SLASH_ANIM_PATH)
	anim:set_state(state)
	anim:on_complete(function()
		fx:erase()
	end)

	Field.spawn(fx, tile)
end

---@param user Entity
---@param props CardProperties
function card_init(user, props)
	-- カード使用時の攻撃力を確定（この時点でカスタムゲージの状態を評価）
	local damage = card_dynamic_damage(user)
	props.damage = damage
	
	return sword:create_action(user, function()
		spawn_artifact(user, "CUSTOM")
		
		-- Attack in a two deep, three tall formation
		create_spell(user, props, 1, -1)
		create_spell(user, props, 1, 0)
		create_spell(user, props, 1, 1)
		create_spell(user, props, 2, -1)
		create_spell(user, props, 2, 0)
		create_spell(user, props, 2, 1)

		Resources.play_audio(AUDIO)
	end)
end
