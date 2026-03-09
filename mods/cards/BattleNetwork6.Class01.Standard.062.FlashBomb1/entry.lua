---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local flashbomb_hp = 10

---@type BombLib
local BombLib = require("dev.konstinople.library.bomb")

local bomb_texture = bn_assets.load_texture("flashbomb_bn6.png")
local bomb_anim_path = bn_assets.fetch_animation_path("flashbomb_bn6.animation")

local palette_1 = bn_assets.load_texture("palette_flashbomb_1.png")
local palette_2 = bn_assets.load_texture("palette_flashbomb_2.png")
local palette_3 = bn_assets.load_texture("palette_flashbomb_3.png")

local flash_audio = bn_assets.load_audio("flashbomb.ogg")

local explosion_texture = bn_assets.load_texture("flashlight.png")
local explosion_anim_path = bn_assets.fetch_animation_path("flashlight.animation")

local bomb = BombLib.new_bomb()
bomb:set_bomb_texture(bomb_texture)
bomb:set_bomb_animation_path(bomb_anim_path)
bomb:set_bomb_shadow(bn_assets.load_texture("bomb_shadow.png"))
bomb:set_execute_sfx(bn_assets.load_audio("lob_bomb.ogg"))
bomb:set_air_duration(50)

bomb:set_bomb_animation_state("FLASH")
bomb:set_bomb_held_animation_state("AIR")

---@param team Team
---@param hit_props HitProps
local create_flash_attack = function(team, hit_props)
	local spell = Spell.new(team)
	spell:set_hit_props(hit_props)

	spell.on_update_func = function(self)
		self:attack_tile()
		self:erase()
	end

	spell.on_attack_func = function(self, other)
		local hit_fx = bn_assets.HitParticle.new("ELEC", math.random(-1, 1), math.random(-0.5, 0.5))
		Field.spawn(hit_fx, other:current_tile())
	end

	return spell
end

---@param team Team
---@param hit_props HitProps
local function create_explosion(team, hit_props)
	local explosion = Artifact.new()
	explosion:set_texture(explosion_texture)
	explosion:set_layer(-1)

	local explosion_anim = explosion:animation()
	explosion_anim:load(explosion_anim_path)
	explosion_anim:set_state("DEFAULT")

	explosion_anim:on_complete(function()
		explosion:delete()
	end)

	local color = Resources.white_flash_color()
	explosion.on_update_func = function()
		explosion:sprite():set_color_mode(ColorMode.Multiply)
		explosion:set_color(color)
	end

	explosion.on_spawn_func = function()
		Field.find_tiles(function(tile)
			local attack = create_flash_attack(team, hit_props)
			Field.spawn(attack, tile)
			return false
		end)
		Resources.play_audio(flash_audio)
	end

	return explosion
end

bomb.swap_bomb_func = function(action)
	local user = action:owner()
	local props = action:copy_card_properties()
	local hit_props = HitProps.from_card(props, user:context())

	local field_bomb = Obstacle.new(Team.Other)

	field_bomb:set_height(34)

	field_bomb:set_health(flashbomb_hp)

	field_bomb:set_owner(user)

	field_bomb:enable_hitbox(false)

	field_bomb:add_aux_prop(AuxProp.new():declare_immunity(~Hit.None))

	-- instantly delete when hit with a Break hit
	local break_defense = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)
	break_defense.defense_func = function(defense, _, defender, hit_props)
		local break_hit = hit_props.element == Element.Break
				or hit_props.secondary_element == Element.Break
				or hit_props.flags & Hit.PierceGuard ~= 0

		if break_hit and not defense:damage_blocked() then
			defender:delete()
		end
	end
	field_bomb:add_defense_rule(break_defense)

	field_bomb:set_texture(bomb_texture)

	if props.short_name == "FlshBom2" then
		field_bomb:set_palette(palette_2)
	elseif props.short_name == "FlshBom3" then
		field_bomb:set_palette(palette_3)
	else
		field_bomb:set_palette(palette_1)
	end

	local bomb_anim = field_bomb:animation()
	bomb_anim:load(bomb_anim_path)
	bomb_anim:set_state("IDLE")

	field_bomb:set_facing(user:facing())
	field_bomb:set_shadow(Shadow.Small)

	local timer = 60

	field_bomb.on_update_func = function(self)
		local elevation = field_bomb:elevation()

		if elevation < 16 and elevation > 0 then
			field_bomb:attack_tile()
			field_bomb:enable_hitbox()
		end

		if elevation > 0 then
			return
		end

		if not self:current_tile():is_walkable() then
			self:delete()
			return
		end

		-- Don't count down if already set to erase
		if self:will_erase_eof() then return end

		if timer == 0 then
			local explosion = create_explosion(user:team(), hit_props)
			explosion:sprite():set_scale(20, 20)
			Field.spawn(explosion, 0, 0)
			self:delete()
			return
		end

		timer = timer - 1
	end

	field_bomb.on_collision_func = function()
		field_bomb:delete()
	end

	return field_bomb
end

---@param user Entity
function card_init(user, props)
	if props.short_name == "FlshBom2" then
		bomb:set_bomb_palette(palette_2)
		flashbomb_hp = 15
	elseif props.short_name == "FlshBom3" then
		bomb:set_bomb_palette(palette_3)
		flashbomb_hp = 20
	else
		bomb:set_bomb_palette(palette_1)
	end

	return bomb:create_action(user, function(main_tile, field_bomb)
		if not main_tile or not main_tile:is_walkable() then return end

		field_bomb:enable_hitbox()
	end)
end
