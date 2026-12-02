local bn_assets = require("BattleNetwork.Assets")

local buster_audio = Resources.load_audio("ring_shoot.ogg")

local ring_texture = bn_assets.load_texture("sand_ring.png")
local ring_anim_path = bn_assets.fetch_animation_path("sand_ring.animation")

function card_init(player, props)
	local action = Action.new(player, "CHARACTER_SHOOT")

	action:override_animation_frames(
		{
			{ 1, 2 },
			{ 2, 3 },
			{ 3, 2 },
			{ 3, 8 }
		}
	)

	action:set_lockout(ActionLockout.new_animation())

	action.on_execute_func = function(self, user)
		local facing = user:facing()

		self:on_anim_frame(1, function()
			local buster = self:create_attachment("BUSTER")
			local buster_sprite = buster:sprite()
			buster:sprite():set_texture(user:texture("battle.png"))
			buster_sprite:set_layer(-1)
			buster_sprite:use_root_shader()

			local buster_anim = buster:animation()
			buster_anim:copy_from(user:animation("battle.animation"))
			buster_anim:set_state("BUSTER", frame_times)
		end)

		self:on_anim_frame(3, function()
			local spell = Spell.new(user:team())

			spell:set_facing(facing)

			spell:set_texture(ring_texture)

			spell:set_elevation(25)

			local spell_anim = spell:animation()
			spell_anim:load(ring_anim_path)
			spell_anim:set_state("DEFAULT")
			spell_anim:set_playback(Playback.Loop)

			local direction = facing
			spell:set_hit_props(
				HitProps.from_card(
					props,
					user:context(),
					Drag.None
				)
			)

			spell.on_spawn_func = function()
				Resources.play_audio(buster_audio)
			end

			spell.on_update_func = function(self)
				self:attack_tile()

				local tile = self:current_tile()

				if self:is_moving() then return end

				if tile:is_edge() then
					self:erase()
					return
				end

				local dest = self:get_tile(direction, 1)

				self:slide(dest, 3)
			end


			spell.on_collision_func = function(self, other)
				local tile = self:current_tile()
			    if tile:state() ~= TileState.Sand and tile:can_set_state(TileState.Sand) then
				  tile:set_state(TileState.Sand)
			    end
				self:erase()
			end

			spell.can_move_to_func = function(tile)
				return true
			end

			Field.spawn(spell, user:get_tile(facing, 1))
		end)
	end
	return action
end
