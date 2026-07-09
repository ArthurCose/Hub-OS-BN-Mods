---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
local start_sound = bn_assets.load_audio("panel_toss1.ogg")
local guard_audio = bn_assets.load_audio("guard.ogg")

-- ガードインパクト用のリソース
local guard_impact_texture = bn_assets.load_texture("shield_impact.png")
local guard_impact_anim_path = bn_assets.fetch_animation_path("shield_impact.animation")

---@param status Status
function status_init(status)
  local owner = status:owner()
  local sprite = owner:sprite()
  
  -- 元のシェーダーエフェクトを保存
  local original_shader_effect = sprite:shader_effect()
  
  -- グレースケールエフェクトを適用
  sprite:set_shader_effect(SpriteShaderEffect.Grayscale)
  
  -- 開始音
  Resources.play_audio(start_sound)
  
  -- 初期持続時間を取得
  local initial_duration = status:remaining_time()
  
  -- 時間管理用コンポーネント
  local component = owner:create_component(Lifetime.ActiveBattle)
  local timer = 0
  local blink_timer = 0
  local blink_active = false
  
  component.on_update_func = function()
    timer = timer + 1
    
    -- 残り60フレーム以下で点滅開始
    local remaining_frames = initial_duration - timer
    if remaining_frames <= 60 then
      blink_timer = blink_timer + 1
      if blink_timer >= 2 then
        blink_timer = 0
        blink_active = not blink_active
        
        if blink_active then
          sprite:set_shader_effect(SpriteShaderEffect.Grayscale)
        else
          sprite:set_shader_effect(original_shader_effect)
        end
      end
    end
    
    -- 時間チェック
    if timer >= initial_duration then
      status:set_remaining_time(0)
    end
  end
  
  -- ダメージ処理（AuxPropで3フレームごとに1ダメージ）
  local damage_aux_prop = AuxProp.new()
      :require_interval(3)
      :drain_health(1)
  owner:add_aux_prop(damage_aux_prop)
  
  -- DefenseRuleで攻撃を受け止める（Invincibleタイプ）
  local concrete_defense = DefenseRule.new(DefensePriority.Body, DefenseOrder.CollisionOnly)
  
  concrete_defense.defense_func = function(defense, attacker, defender, hit_props)
    -- インビジブル（無敵）状態の場合は何もしない（すり抜けさせる）
    if owner:intangible() then
      return
    end

    local is_break_or_pierceguard = (hit_props.flags & Hit.PierceGuard ~= 0) or
      (hit_props.flags & Hit.Break ~= 0)
    local is_drain_attack = hit_props.flags & Hit.Drain ~= 0

    -- Break属性またはPierceGuard攻撃の場合は、コンクリートを解除してダメージを通す
    if is_break_or_pierceguard then
      -- ガードインパクトエフェクトを表示
      local guard_effect = Artifact.new()
      guard_effect:set_texture(guard_impact_texture)
      guard_effect:set_facing(owner:facing())

      local effect_sprite = guard_effect:sprite()
      effect_sprite:set_layer(-2)
      local width = owner:sprite():width()
      local height = owner:height()

      effect_sprite:set_offset(
        math.random(-width * 0.25, width * 0.25),
        math.random(-height * 0.75, -height * 0.25)
      )

      local effect_anim = guard_effect:animation()
      effect_anim:load(guard_impact_anim_path)
      effect_anim:set_state("DEFAULT")
      effect_anim:on_complete(function()
        guard_effect:delete()
      end)

      Field.spawn(guard_effect, owner:current_tile())

      -- 状態異常を解除
      status:set_remaining_time(0)

      -- ダメージは通す（block_damage()を呼ばない）
      return
    end

    -- Drain攻撃は、コンクリートを解除せずにダメージだけ通す
    if is_drain_attack then
      return
    end

    -- Break/PierceGuard/Drain以外の攻撃は完全にブロック
    defense:block_damage()

    -- ガード音とエフェクトを表示
    Resources.play_audio(guard_audio)

    local guard_effect = Artifact.new()
    guard_effect:set_texture(guard_impact_texture)
    guard_effect:set_facing(owner:facing())

    local effect_sprite = guard_effect:sprite()
    effect_sprite:set_layer(-2)
    local width = owner:sprite():width()
    local height = owner:height()

    effect_sprite:set_offset(
      math.random(-width * 0.25, width * 0.25),
      math.random(-height * 0.75, -height * 0.25)
    )

    local effect_anim = guard_effect:animation()
    effect_anim:load(guard_impact_anim_path)
    effect_anim:set_state("DEFAULT")
    effect_anim:on_complete(function()
      guard_effect:delete()
    end)

    Field.spawn(guard_effect, owner:current_tile())
  end
  
  owner:add_defense_rule(concrete_defense)
  
  -- 状態異常終了時の処理
  status.on_delete_func = function()
    sprite:set_shader_effect(original_shader_effect)
    owner:remove_defense_rule(concrete_defense)
    owner:remove_aux_prop(damage_aux_prop)
    component:eject()
  end
end
