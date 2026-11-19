---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")

local TEXTURE = ("vine.png")
local ANIM_PATH = ("vine.animation")

local frame_data = { { 1, 8 }, { 1, 2 }, { 1, 2 }, { 1, 15 } }

local RECOVER_TEXTURE = bn_assets.load_texture("recover.png")
local RECOVER_ANIMATION_PATH = bn_assets.fetch_animation_path("recover.animation")
local RECOVER_SFX = bn_assets.load_audio("recover.ogg")
local ball_texture = Resources.load_texture("tornado.png")
local ball_anim_path = "tornado.animation"

local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

local function create_tornado(player, props)
    -- Set the spell to use your team
    local spell = Spell.new(player:team())

    -- Use the facing to stop the spell being backwards if used at the edge of your area
    local direction = player:facing()
    spell:set_facing(direction)

    -- Make it look like a fireball
    spell:set_texture(ball_texture)

    -- Set the hit properties
    spell:set_hit_props(props)

    -- Use layering to draw on top of enemies
    local sprite = spell:sprite()
    sprite:set_layer(-1)

    -- obtain and set up the animation so it knows how to draw
    -- instead of just using the entire sprite sheet
    local animation = spell:animation()
    animation:load(ball_anim_path)
    animation:set_state("")
    animation:set_playback(Playback.Loop)

    local buster_point = player:animation():get_point("BUSTER")
    spell:set_offset(spell:offset().x, -15)

    -- Need the field to spawn stuff

    -- Determine if we hit anything
    spell.on_update_func = function(spell)
        -- get the tile.
        -- do this sort of thing to avoid calling the same functions over and over.
        local spell_tile = spell:current_tile()
        -- deal damage.
        spell_tile:attack_entities(spell)

        -- Obtain the destination tile.
        local dest = spell:get_tile(spell:facing(), 1)

        if not dest then
            spell:delete()
        end

        --Slide to the next tile at 5 frames per tile. It's meant to be fast.
        spell:slide(dest, 5)
    end



    return spell
end

function player_init(player)
    player:set_height(65)
    player:set_texture("battle.png")
    player:load_animation("battle.animation")

    skins:apply_on_input(player, function(alternate_index)
        if alternate_index == 1 then
            player:set_name("PlntMn\u{e001}")
        end
    end)

    local emotions = EmotionsLib.implement_supported_full(player)
    emotions.synchro:set_ring_animation_state("BIG")

    local wood_heal_aux_prop

    wood_heal_aux_prop = AuxProp.new()
        :require_card_primary_element(Element.Wood)
        :require_card_time_freeze(false)
        :require_action(ActionType.Card)
        :update_context(function(context)
            player:set_health(player:health() + math.min(player:max_health() * 0.04, 40))

            Resources.play_audio(RECOVER_SFX)

            local artifact = Artifact.new()
            artifact:set_texture(RECOVER_TEXTURE)
            artifact:sprite():set_layer(-2)

            local artifact_anim = artifact:animation()
            artifact_anim:load(RECOVER_ANIMATION_PATH)
            artifact_anim:set_state("DEFAULT")
            artifact_anim:on_complete(function()
                artifact:delete()
            end)

            Field.spawn(artifact, player:current_tile())

            return context
        end)
    player:add_aux_prop(wood_heal_aux_prop)

    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end

    local stab_aux_prop = AuxProp.new()
        :require_card_element(Element.Wood)
        :require_card_time_freeze(false)
        :increase_card_damage(10)
    player:add_aux_prop(stab_aux_prop)


    -- 在函數外面架設一個影子冷卻開關，並記錄上一次成功施放的時間


    player.charged_attack_func = function()
        local action = Action.new(player, "CHARACTER_SHOOT")
        action:override_animation_frames(frame_data)
        action.on_execute_func = function(self, user)
            local hit_props = HitProps.new(
                (5 + (user:attack_level() * 10)),
                Hit.flinch | Hit.Flash,
                Element.Wood,
                user:context()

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
                local spell1 = create_tornado(player, hit_props)
                Field.spawn(spell1, player:get_tile(player:facing(), 1))
            end)
        end

        return action
    end


    local special_cd = 0
    player:create_component(Lifetime.ActiveBattle).on_update_func = function()
        if special_cd > 0 then special_cd = special_cd - 1 end
    end

    -- special attack
    -- -------------------------------------------------------------
    -- player_init (player) 內部：特別攻擊邏輯重構
    -- -------------------------------------------------------------

    player.special_attack_func = function()
        -- 1. 建立動作並設定鎖定序列
        local action = Action.new(player, "CHARACTER_SWING_HAND")
        action:set_lockout(ActionLockout.new_sequence())
        special_cd = 1000 -- 設定冷卻時間為 300 影格（5 秒）
        -- 2. 建立動作步驟，設定外層 180 影格的總倒數（用來控制收招時間）
        local step = action:create_step()
        local action_timer = 180

        step.on_update_func = function(self)
            action_timer = action_timer - 1
            if action_timer <= 0 then
                self:complete_step() -- 180 影格到期，強制成功收回動作
            end
        end

        -- 3. 當動作正式執行時觸發的邏輯
        action.on_execute_func = function()
            local user = player
            local facing = user:facing() -- 取得玩家面向，修正後面 direction 未定義的問題

            -- 建立植物物件（Artifact）來管理內層的時間軸
            local plant = Artifact.new()
            local active_spells = {}

            local plant_timer = 0
            local attack_started = false

            -- 確保植物物件被註冊到遊戲世界中，否則它的 on_update_func 永遠不會執行
            Field.spawn(plant, user:current_tile())

            plant.on_update_func = function(self_plant)
                plant_timer = plant_timer + 1

                -- 當植物計時器來到 20 影格，且攻擊尚未開始時，觸發藤蔓生成
                if plant_timer == 20 and not attack_started then
                    attack_started = true

                    -- 尋找場上所有可以被攻擊且非同隊的敵人
                    local enemies = Field.find_characters(function(other)
                        return other:hittable() and other:team() ~= user:team()
                    end)

                    -- 遍歷所有找到的敵人，在他們的格子上建立藤蔓法術（Spell）
                    for _, target in ipairs(enemies) do
                        local tile = target:current_tile()

                        -- 檢查格子狀態是否正常（不可為 Broken 或其他不合法狀態）
                        if tile and tile:state() ~= TileState.Broken then
                            -- 建立法術物件
                            local spell = Spell.new(user:team())
                            spell:set_facing(facing)
                            spell:set_texture("vine.png")

                            -- 載入並播放藤蔓動畫
                            local anim2 = spell:animation()
                            anim2:load("vine.animation")
                            anim2:set_state("DEFAULT")
                            anim2:set_playback(Playback.Once)
                            anim2:apply(spell:sprite())

                            -- 將建立好的法術存入列表中，以便後續統一管理
                            table.insert(active_spells, spell)

                            -- 修正原本變數污染的 Bug：將 delay、interval 與 hit_count 獨立綁在法術物件本身
                            spell.delay = 28
                            spell.interval = 12
                            spell.hit_count = 0

                            -- -------------------------------------------------------------
                            -- 法術自身的每格更新邏輯（處理傷害判定與狀態附加）
                            -- -------------------------------------------------------------
                            spell.on_update_func = function(self_spell)
                                self_spell.delay = self_spell.delay - 1

                                -- 28 影格倒數結束，開始進行攻擊與附加狀態
                                if self_spell.delay <= 0 then
                                    local tile2 = self_spell:current_tile()

                                    -- 如果法術所在的格子不存在，直接自我刪除並結束
                                    if not tile2 then
                                        self_spell:delete()
                                        return
                                    end

                                    -- 檢查目標是否依然待在畫面上
                                    local target_still_there = false
                                    tile2:find_characters(function(other)
                                        if other:hittable() and other:team() ~= user:team() then
                                            target_still_there = true
                                        end
                                        return false -- 繼續尋找下一個，不中斷走訪
                                    end)

                                    -- 如果敵人已經跑走或不見了，藤蔓直接提早消失
                                    if not target_still_there then
                                        self_spell:delete()
                                        return
                                    end

                                    -- 修正原有未宣告 status 的 Bug：正確 new 出狀態物件並設定

                                    -- 設定法術的命中屬性（修正 direction 為 facing）
                                    -- 【超完美修正】：將藤蔓以 Hit.Vine 的形式，與其他命中屬性直接用 | 疊加！
                                    -- 【最終修正】：恢復 .new() 語法，並保持 Field.width() 的括號
                                    local props = HitProps.new(
                                        (5 + (player:attack_level() * 5)),
                                        Hit.Drag | Hit.Flinch | Hit.Flash | Hit.Vine, -- 使用範例確認合法的三個 Flag
                                        Element.Wood,
                                        user:context(),
                                        Drag.new(facing, Field.width()) -- 確保 Field.width() 有加小括號
                                    )

                                    -- 注入你查到的藤蔓 flag 特性


                                    -- 套用設定好的命中屬性
                                    self_spell:set_hit_props(props)

                                    -- 觸發格子上的實體攻擊判定
                                    tile2:attack_entities(self_spell)


                                    -- 累加打擊次數
                                    self_spell.hit_count = self_spell.hit_count + 1

                                    -- 如果打滿 3 次，藤蔓功成身退，自我刪除
                                    if self_spell.hit_count >= 3 then
                                        self_spell:delete()
                                        return
                                    end

                                    -- 重置倒數時間，等待下一次間隔（12影格）再次進行攻擊判定
                                    self_spell.delay = self_spell.interval
                                end
                            end

                            -- 【核心修正】：必須在 for 迴圈內部、法術一設定完，就立刻 Spawn 到地圖上！
                            Field.spawn(spell, tile)
                        end
                    end
                end

                -- -------------------------------------------------------------
                -- 第 4 頁的 Wait 倒數邏輯：處理所有 active_spells 的後續清理
                -- -------------------------------------------------------------
                if plant_timer == 20 and attack_started then
                    -- 在植物物件（self_plant）上初始化一個 wait 計時器，修正原本 self2 未定義的 Bug
                    if not self_plant.wait then
                        self_plant.wait = 15
                    end

                    self_plant.wait = self_plant.wait - 1

                    -- 當 wait 倒數結束，確保清理所有殘留的藤蔓法術，並刪除植物物件本身
                    if self_plant.wait <= 0 then
                        for _, s in ipairs(active_spells) do
                            if s then
                                s:delete()
                            end
                        end
                        self_plant:delete() -- 清理植物物件，釋放記憶體
                    end
                end
            end
        end

        return action
    end
end
