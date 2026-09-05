---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local buster_texture = Resources.load_texture("LineBusterFire.png")
local buster_anim_path = "LineBuster.animation"
local FIRE_TOWER_TEXTURE = bn_assets.load_texture("fire_tower.png")
local FIRE_TOWER_ANIM_PATH = bn_assets.fetch_animation_path("fire_tower.animation")
local FIRE_AUDIO = bn_assets.load_audio("fireburn.ogg")

function card_init(user, props)
	local FRAMES = { { 1, 8 }, { 1, 12 }, { 1, 20 } }

	local action = Action.new(user, "CHARACTER_SHOOT")

	action:override_animation_frames(FRAMES)

	action:set_lockout(ActionLockout.new_animation())

	action.on_execute_func = function(self, user)
		local buster = self:create_attachment("BUSTER")
		local buster_sprite = buster:sprite()
		buster_sprite:set_texture(buster_texture)
		buster_sprite:set_layer(-1)
		local buster_anim = buster:animation()

		buster_anim:load(buster_anim_path)
		buster_anim:set_state("SPAWN")
		buster_anim:apply(buster_sprite)
		buster_anim:on_complete(function()
			buster_anim:set_state("ATTACK_LOOP")
			buster_anim:set_playback(Playback.Loop)
		end)

		local center_tile = user:get_tile(user:facing(), 2)

		self:on_anim_frame(2, function()
			Resources.play_audio(FIRE_AUDIO)
			spawn_spell(user, props, center_tile)
			spawn_spell(user, props, center_tile:get_tile(Direction.Up, 1))
			spawn_spell(user, props, center_tile:get_tile(Direction.Down, 1))
			spawn_spell(user, props, center_tile:get_tile(Direction.Left, 1))
			spawn_spell(user, props, center_tile:get_tile(Direction.Right, 1))
		end)
	end

	return action
end

function spawn_spell(user, props, spawn_tile)
	if not spawn_tile or spawn_tile:is_edge() or not spawn_tile:is_walkable() then return end

	local fire = Spell.new(user:team())
	fire:set_texture(FIRE_TOWER_TEXTURE)
	fire:sprite():set_layer(-3)

	local fire_anim = fire:animation()
	fire_anim:load(FIRE_TOWER_ANIM_PATH)
	fire_anim:set_state("SPAWN")

	local loop_time = 0
	local in_loop = false

	fire_anim:on_complete(function()
		fire_anim:set_state("LOOP")
		fire_anim:set_playback(Playback.Loop)
		in_loop = true
	end)

	local hit_props = HitProps.from_card(props, user:context())
	fire:set_facing(user:facing())
	fire:set_hit_props(hit_props)

	fire.on_spawn_func = function()
		fire:attack_tile()
	end

	fire.on_update_func = function()
		if in_loop then
			loop_time = loop_time + 1


			fire:attack_tile()

			if loop_time >= 40 then
				in_loop = false
				fire_anim:set_state("DESPAWN")
				fire_anim:on_complete(function()
					fire:erase()
				end)
			end
		end
	end

	Field.spawn(fire, spawn_tile)
end
