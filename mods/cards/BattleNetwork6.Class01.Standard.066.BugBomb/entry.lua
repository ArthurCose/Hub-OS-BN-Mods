---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

---@type BombLib
local BombLib = require("dev.konstinople.library.bomb")

local bomb_texture = bn_assets.load_texture("bomb.png")
local bomb_anim_path = bn_assets.fetch_animation_path("bomb.animation")

local land_audio = bn_assets.load_audio("dice_land.ogg")

local bomb = BombLib.new_bomb()
bomb:set_bomb_texture(bomb_texture)
bomb:set_bomb_animation_path(bomb_anim_path)
bomb:set_bomb_shadow(bn_assets.load_texture("bomb_shadow.png"))
bomb:set_execute_sfx(bn_assets.load_audio("lob_bomb.ogg"))
bomb:set_air_duration(52)

bomb:set_bomb_animation_state("BUG")
bomb:set_bomb_held_animation_state("BUG")

bomb.swap_bomb_func = function(action)
	local user = action:owner()
	local props = action:copy_card_properties()
	local hit_props = HitProps.from_card(props, user:context())
    local audio_played = false
	
	local function decide_bug(attacker, other)
		if Player.from(other) == nil then return end

		local bug_list = {
			"BattleNetwork6.Bugs.BattleHPBug",
			"BattleNetwork6.Bugs.CustomBug",
			"BattleNetwork6.Bugs.PanelBug",
			"BattleNetwork6.Bugs.BusterBug"
		}

		local chosen_bug = bug_list[math.random(1, #bug_list)];

		other:boost_augment(chosen_bug, 1)
	end

	local function create_spell()
		local spell = Spell.new(user:team())
		spell:set_hit_props(hit_props)

		spell.on_update_func = function(self)
			self:attack_tile()
			self:erase()
		end

		spell.on_attack_func = function(self, other)
			decide_bug(self, other)
		end

		return spell
	end

	local field_bomb = Obstacle.new(Team.Other)

	field_bomb:set_texture(bomb_texture)

	local bomb_anim = field_bomb:animation()
	bomb_anim:load(bomb_anim_path)
	bomb_anim:set_state("BUG")

	field_bomb:set_facing(user:facing())
	field_bomb:set_shadow(Shadow.Small)
	field_bomb:enable_hitbox(false)

	local timer = 60

	field_bomb.on_update_func = function(self)
		local elevation = field_bomb:elevation()

		if elevation < 16 and elevation > 0 then
			field_bomb:attack_tile()
			field_bomb:enable_hitbox()
		end

		if elevation > 0 then return end

		if not self:current_tile():is_walkable() then
			self:delete()
			return
		end

        if audio_played == false then
            audio_played = true
            Resources.play_audio(land_audio)
        end

		-- Don't count down if already set to erase
		if self:will_erase_eof() then return end

		timer = timer - 1

		if timer == 0 then
			local start = {
				x = self:current_tile():x(),
				y = self:current_tile():y()
			}

			for x = -1, 1, 1 do
				for y = -1, 1, 1 do
					local tile = Field.tile_at(start.x + x, start.y + y)

					if not tile or tile:is_edge() then goto continue end

					Field.spawn(create_spell(), tile)
					Field.spawn(Explosion.new(), tile)

					::continue::
				end
			end

			self:erase()
		end
	end

	field_bomb.on_collision_func = function()
		field_bomb:delete()
	end

	field_bomb.on_attack_func = function(self, other)
		decide_bug(self, other)
	end

	return field_bomb
end

---@param user Entity
function card_init(user, props)
	return bomb:create_action(user, function(main_tile, field_bomb)
		if not main_tile or not main_tile:is_walkable() then return end

		field_bomb:enable_hitbox(true)
	end)
end
