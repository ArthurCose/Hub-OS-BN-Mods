local bn_assets = require("BattleNetwork.Assets")

---@type BombLib
local BombLib = require("dev.konstinople.library.bomb")

local bomb = BombLib.new_bomb()
bomb:set_bomb_texture(bn_assets.load_texture("bomb.png"))
bomb:set_bomb_animation_path(bn_assets.fetch_animation_path("bomb.animation"))

bomb:set_bomb_animation_state("ENERGY")
bomb:set_bomb_held_animation_state("ENERGY_HELD")
bomb:set_execute_sfx(bn_assets.load_audio("lob_bomb.ogg"))
bomb:set_bomb_shadow(bn_assets.load_texture("bomb_shadow.png"))

local explosion_audio = bn_assets.load_audio("explosion_energy_bomb.ogg")
local explosion_texture = bn_assets.load_texture("explosion_energy_bomb.png")
local explosion_anim_path = bn_assets.fetch_animation_path("explosion_energy_bomb.animation")

---@param user Entity
function card_init(user, props)
	-- use user before the callback, because they may be deleted by the time the bomb lands
	local team = user:team()
	local facing = user:facing()
	local hit_props = HitProps.from_card(
		props,
		user:context()
	)

	return bomb:create_action(user, function(tile)
		if not tile or not tile:is_walkable() then return end

		-- spawn explosion
		local explosion = Artifact.new()
		local explosion_anim = explosion:animation()
		local explosion_sprite = explosion:sprite()

		explosion:set_facing(facing)
		explosion_sprite:set_texture(explosion_texture)
		explosion_anim:load(explosion_anim_path)
		explosion_anim:set_state("DEFAULT")
		explosion_anim:on_complete(function()
			explosion:erase()
		end)

		explosion.on_spawn_func = function()
			Resources.play_audio(explosion_audio)
		end

		for i = 4, 15, 5 do
			explosion_anim:on_frame(i, function()
				local spell = Spell.new(team)
				spell:set_facing(facing)
				spell:set_hit_props(hit_props)

				spell.on_update_func = function(self)
					self:current_tile():attack_entities(self)
					self:erase()
				end

				Field.spawn(spell, tile)
			end)
		end

		Field.spawn(explosion, tile)
	end)
end
