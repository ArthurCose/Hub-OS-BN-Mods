---@diagnostic disable: unused-local
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")

local CLOUD_TEXTURE = Resources.load_texture("thunder_cloud.png")
local CLOUD_ANIM_PATH = "thunder_cloud.animation"
local APPEAR_AUDIO = bn_assets.load_audio("appear.ogg")

function player_init(player)
   player:set_height(70)
   player:load_animation("battle.animation")
   player:set_texture(Resources.load_texture("battle.png"))
   local random_type = math.random(1, 3)

   if random_type == 3 then
        player:set_texture("battle2.png")
        player:set_name("ThdrMnSP")
    else
        player:set_texture("battle.png")
    end
    player:load_emotions_animation("emotions.animation")
    player:set_emotion("NORMAL")

    local emotions = EmotionsLib.implement_supported_full(player)
    emotions.synchro:set_ring_animation_state("BIG")

    -- Elec +30
    player:add_aux_prop(
        AuxProp.new()
        :require_card_primary_element(Element.Elec)
        :require_card_time_freeze(false)
        :increase_card_damage(30)
    )

    -- ThunderMan Cloud Passive
	local function spawn_cloud()
		local cloud = Obstacle.new(player:team())
		cloud:set_texture(CLOUD_TEXTURE)
		cloud:set_facing(player:facing())
		cloud:enable_sharing_tile(true)
		cloud:enable_hitbox(false)
		cloud:ignore_negative_tile_effects(true)
		cloud:ignore_hole_tiles(true)

		local cloud_anim = cloud:animation()
		cloud_anim:load(CLOUD_ANIM_PATH)
		cloud_anim:set_state("CLOUD")
		cloud_anim:set_playback(Playback.Loop)
		local hit_props = HitProps.new(0, Hit.Paralyze, Element.None)
		hit_props.status_durations[Hit.Paralyze] = 60
		cloud:set_hit_props(hit_props)

		local time = 0
		local slide_time = 25
		local forward = true
		local stop = false
		local rng = math.random(100)
		local a_tiles = Field.find_tiles(function(tile)
			if not tile then return false end
			if tile:is_edge() then return false end
			if tile:get_tile(cloud:facing_away(), 1):is_edge() then return false end
			if tile:get_tile(cloud:facing_away(), 2):is_edge() then return true end
			return false
		end)

		local e_tiles = Field.find_tiles(function(tile)
			if not tile then return false end
			if tile:is_edge() then return false end
			if tile:get_tile(cloud:facing(), 1):is_edge() then return true end
			return false
		end)

		cloud.on_spawn_func = function()
			Resources.play_audio(APPEAR_AUDIO)
		end
		
		cloud.on_update_func = function(self)
			if cloud_anim:state() == "CLOUD" then
				rng = math.random(100)
				if rng <= 1 then
					cloud_anim:set_state("CLOUD_SPARK")
					cloud_anim:on_complete(function()
						cloud_anim:set_state("CLOUD")
						cloud_anim:set_playback(Playback.Loop)
					end)
				end
			end
			stop = false
			time = time + 1
			if time <= 30 then return end

			local cloud_tile = self:current_tile()
			local dest = self:get_tile(self:facing(), 1)
			if forward then
				dest = self:get_tile(self:facing(), 1)
			else
				dest = self:get_tile(self:facing_away(), 1)
			end

			for i = 1, #a_tiles, 1 do
				if cloud_tile == a_tiles[i] then
					forward = true
					dest = self:get_tile(Direction.Up, 1)
				end
			end

			for i = 1, #e_tiles, 1 do
				if cloud_tile == e_tiles[i] then
					forward = false
					dest = self:get_tile(Direction.Down, 1)
				end
			end

			if dest:is_edge() then
				if forward then
					dest = self:get_tile(self:facing(), 1)
				else
					dest = self:get_tile(self:facing_away(), 1)
				end
			end

			self:attack_tile()

			if self:is_sliding() == false then

				if cloud_tile:is_edge() then self:delete() end

				dest:find_obstacles(function(obs)
					if cloud:team() ~= Team.Other then
						if obs:team() ~= cloud:team() then
							stop = true
						end
					elseif obs then
						stop = true
					end
					return false
				end)
				if not stop then
					self:slide(dest, slide_time)
				end
			end
		end

		cloud.can_move_to_func = function()
			return true
		end

		Field.spawn(cloud, a_tiles[1])
	end

    player.on_battle_start_func = function()
        spawn_cloud()
    end

    player.normal_attack_func = function()
        return Buster.new(player, false, player:attack_level())
    end

    -- 130f-110f
    player.calculate_charge_time_func = function() return 135 - player:charge_level() * 5 end

    player.charged_attack_func = function()
        -- 1. 宣告一個空的卡片屬性變數，用來承接接下來被抽中的晶片
        local card_props
        card_props = CardProperties.from_package("Tim.chip.standard.06.VoltTrack")
        card_props.damage = 60 + math.min(5, player:attack_level()) * 15
        card_props.hit_flags = Hit.Flinch | Hit.Flash
        card_props.secondary_element = Element.None

        -- 3. 完美封裝回傳：不論抽到哪一張卡，最後統一由 Action 丟出去執行
        return Action.from_card(player, card_props)
    end

    local special_cd = 0
    player:create_component(Lifetime.ActiveBattle).on_update_func = function()
        if special_cd > 0 then special_cd = special_cd - 1 end
    end
    -- special attack
    player.special_attack_func = function()
        if special_cd > 0 then return end
        local card_props = CardProperties.from_package("BattleNetwork2.player.card.shaking.cloud")
        card_props.damage = math.min(5, player:attack_level()) * 10
        special_cd = 400
        return Action.from_card(player, card_props)
    end
end









