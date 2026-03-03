local bn_assets = require("BattleNetwork.Assets")

local MRS_TEXTURE = Resources.load_texture("MeteorRedSun.png")
local MRS_ANIM_PATH = ("MeteorRedSun.animation")

local METEOR_TEXTURE = bn_assets.load_texture("meteor.png")
local METEOR_ANIM_PATH = bn_assets.fetch_animation_path("meteor.animation")
local METEOR_AUDIO = bn_assets.load_audio("meteor_land.ogg")

local EXPLOSION_TEXTURE = bn_assets.load_texture("ring_explosion.png")
local EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("ring_explosion.animation")

local spawn_audio = Resources.load_audio("MRS_appear.ogg")
local create_audio = Resources.load_audio("MRS_create.ogg")
local impact_audio = Resources.load_audio("MRS_attack.ogg")
local SPELL_EXPLOSION_TEXTURE = bn_assets.load_texture("spell_explosion.png")
local SPELL_EXPLOSION_ANIM_PATH = bn_assets.fetch_animation_path("spell_explosion.animation")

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
    local start_tile = player:current_tile()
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
    
    local start_tile = player:current_tile()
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

function card_init(actor, props)
    local action = Action.new(actor, "CARD_USE")
    action:set_lockout(ActionLockout.new_sequence())
    
    action:create_step()
    
    action.on_execute_func = function()
        local frame_count = 0
        local meteors_finished = false
        local wait_frames = 60

        actor:hide()
        
        -- spawn アニメーションを再生
        local spawn_artifact = Artifact.new()
        spawn_artifact:set_texture(MRS_TEXTURE)
        local spawn_anim = spawn_artifact:animation()
        spawn_anim:load(MRS_ANIM_PATH)
        spawn_anim:set_state("spawn")
        
        local offset_x = -40
        if actor:facing() == Direction.Left then
            offset_x = 40
        end
        spawn_artifact:set_offset(offset_x, -108)
        local tile = actor:current_tile()
        Field.spawn(spawn_artifact, tile)
        
        Resources.play_audio(spawn_audio)
        
        local actor_x = tile:x()
        local actor_y = tile:y()
        
        -- 前方3タイルの位置を計算
        local center_x = actor_x
        if actor:facing() == Direction.Right then
            center_x = actor_x + 3
        elseif actor:facing() == Direction.Left then
            center_x = actor_x - 3
        end
        
        local tile_list = {}
        
        if actor:facing() == Direction.Right then
            for x = center_x + 1, center_x - 1, -1 do
                for y = actor_y - 1, actor_y + 1 do
                    local target_tile = Field.tile_at(x, y)
                    if target_tile and not target_tile:is_edge() and target_tile:team() ~= actor:team() then
                        table.insert(tile_list, target_tile)
                    end
                end
            end
        else
            for x = center_x - 1, center_x + 1 do
                for y = actor_y - 1, actor_y + 1 do
                    local target_tile = Field.tile_at(x, y)
                    if target_tile and not target_tile:is_edge() and target_tile:team() ~= actor:team() then
                        table.insert(tile_list, target_tile)
                    end
                end
            end
        end
        

        local meteor_spawn_timings = {}
        for i = 0, 27, 1 do
            table.insert(meteor_spawn_timings, 40 + (10 * i))
        end
        
        local tile_list_index = 1
        local timing_index = 1
        local meteor_checks = 0
        local mrs_attack_spawned = false
        local mrs_wait_frames = 40
        
        -- 3マス前のタイルを取得
        local mrs_target_x = actor_x
        if actor:facing() == Direction.Right then
            mrs_target_x = actor_x + 3
        elseif actor:facing() == Direction.Left then
            mrs_target_x = actor_x - 3
        end
        local mrs_target_tile = Field.tile_at(mrs_target_x, actor_y)
        
       
        action.on_update_func = function()
            frame_count = frame_count + 1
            
            if frame_count == 10 then
                Resources.play_audio(create_audio)
            end

            -- 3マス前のタイルが存在しない場合、処理を終了 
            if frame_count == 35 then
                if not mrs_target_tile then
                    spawn_artifact:erase()
                    actor:reveal()
                    action:end_action()
                end
            end
            -- Meteor攻撃の処理
            if meteor_checks < 27 and frame_count == meteor_spawn_timings[timing_index] then
                local destination_tile = tile_list[tile_list_index]
                if destination_tile then
                    local meteor = create_meteor(actor, props, destination_tile)
                    Field.spawn(meteor, destination_tile)
                end
                
                tile_list_index = tile_list_index + 1
                if tile_list_index > #tile_list then
                    tile_list_index = 1
                end
                
                meteor_checks = meteor_checks + 1
                timing_index = math.min(27, timing_index + 1)
                
                if meteor_checks >= 27 then
                    meteors_finished = true
                end
            end
            
            -- Meteor攻撃完了後20フレーム待ってMRS攻撃
            if meteors_finished and not mrs_attack_spawned then
                mrs_wait_frames = mrs_wait_frames - 1
                if mrs_wait_frames <= 0 and mrs_target_tile then
                    spawn_artifact:erase()
                    local mrs_attack = create_mrs_attack(actor, props, mrs_target_tile)
                    Field.spawn(mrs_attack, mrs_target_tile)
                    mrs_attack_spawned = true
                end
            end
            
            -- MRS攻撃が完了したら待機してから終了
            if mrs_attack_spawned then
                wait_frames = wait_frames - 1
                if wait_frames <= 0 then
                    actor:reveal()
                    action:end_action()
                end
            end
        end
    end
    
    return action
end