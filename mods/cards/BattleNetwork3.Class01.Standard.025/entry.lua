local bn_assets = require("BattleNetwork.Assets")

---@type BombLib
local BombLib = require("dev.konstinople.library.bomb")

local bomb = BombLib.new_bomb()
bomb:set_bomb_texture(Resources.load_texture("ball.png"))
bomb:set_bomb_animation_path(_folder_path .. "bomb.animation")
bomb:set_bomb_shadow(bn_assets.load_texture("bomb_shadow.png"))
bomb:set_execute_sfx(bn_assets.load_audio("lob_bomb.ogg"))


local PANEL_SFX = bn_assets.load_audio("paneldamage.ogg")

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
		if not tile or not tile:is_walkable() then
			return
		end
		if tile:is_reserved() then
			tile:set_state(TileState.Cracked)
		else
			tile:set_state(TileState.Broken)
		end

		Resources.play_audio(PANEL_SFX)

		-- spawn explosion
		Field.spawn(Poof.new(), tile)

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
