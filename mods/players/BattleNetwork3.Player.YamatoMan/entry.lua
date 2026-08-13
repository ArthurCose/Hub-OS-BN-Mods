---@diagnostic disable: unused-local
local bn_assets = require("BattleNetwork.Assets")
---@type BattleNetwork.Emotions
local EmotionsLib = require("BattleNetwork.Emotions")
---@type BattleNetwork.PlayerSkins
local SkinsLib = require("BattleNetwork.PlayerSkins")
---@type SwordLib
local SwordLib = require("dev.konstinople.library.sword")

local sword = SwordLib.new_sword()
sword:set_default_blade_texture(bn_assets.load_texture("sword_blades.png"))
sword:set_default_blade_animation_path(bn_assets.fetch_animation_path("sword_blades.animation"))

local SLASH_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")
local AUDIO = bn_assets.load_audio("sword.ogg")


local skins = SkinsLib.new_skins()
skins:add_skin({ texture = Resources.load_texture("battle2.png") })

local CARD_CHARGE_TIME = 60

function player_init(player)
	player:set_height(73)
	player:set_texture("battle.png")
	player:load_animation("battle.animation")
	player:boost_augment("BattleNetwork6.Program13.UnderShirt", 1)

	local random_type = math.random(1, 3)

	skins:apply_on_input(player, function(alternate_index)
		if alternate_index == 1 then
			player:set_name("JapnMan\u{e001}")
		end
	end)

	local emotions = EmotionsLib.implement_supported_full(player)
	emotions.synchro:set_ring_animation_state("BIG")

	player.normal_attack_func = function()
		return Buster.new(player, false, player:attack_level())
	end

	player.calculate_charge_time_func = function()
		return 75 - math.min(player:charge_level(), 5) * 5
	end

	player.charged_attack_func = function()
		local card_props = CardProperties.from_package("SF3.Class01.Standard.020.02.Illegal.SwordFighter1")
		card_props.damage = player:attack_level() * 20 + 5
		return Action.from_card(player, card_props)
	end

	local special_cd = 0
	player:create_component(Lifetime.ActiveBattle).on_update_func = function()
		if special_cd > 0 then special_cd = special_cd - 1 end
	end


	player.calculate_card_charge_time_func = function(self, card)
		local can_charge = not card.time_freeze and
				(card.element == Element.Sword or card.secondary_element == Element.Sword)

		if not can_charge then
			return
		end

		return 50
	end

	player.charged_card_func = function(self, card)
		local card_props = CardProperties.from_package("dev.delta.card.sonicsword")
		special_cd = 100
		card_props.damage = player:attack_level() * 25 + 5

		return Action.from_card(player, card_props)
	end
end
