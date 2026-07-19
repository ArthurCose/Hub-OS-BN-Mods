local bn_assets = require("BattleNetwork.Assets")

local SLASH = bn_assets.load_audio("sword.ogg")
local APPEAR = bn_assets.load_audio("appear.ogg")
local RISE = bn_assets.load_audio("bug_power.ogg")

local TEXTURE = bn_assets.load_texture("summon_black.png")
local ANIM_PATH = bn_assets.fetch_animation_path("summon_black.animation")

local SWORD_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SWORD_ANIM_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")

function card_init(user, props)
	local action = Action.new(user, "CHARACTER_IDLE")
	action:set_lockout(ActionLockout.new_sequence())

	action:create_step()

	action.on_execute_func = function(self, user)
		local hit_props = HitProps.from_card(props, user:context())

		local team = user:team()
		local facing = user:facing()
		local away = user:facing_away()

		local tile = user:get_tile(facing, 1)

		if not tile or tile:is_edge() or tile:is_walkable() then
			self:end_action()
			return
		end

		local nightmare = Artifact.new(team)
		nightmare:set_facing(facing)
		nightmare:set_texture(TEXTURE)

		local anim = nightmare:animation()
		anim:load(ANIM_PATH)

		local function nightmare_escape()
			local artifact = bn_assets.MobMove.new("MEDIUM_END")

			artifact:set_offset(0, -30)

			local i = 0

			artifact.on_update_func = function()
				i = i + 1

				if i == 2 then
					nightmare:hide()
				end
			end

			artifact:animation():on_complete(function()
				artifact:erase()
				nightmare:erase()
			end)

			Field.spawn(artifact, nightmare:current_tile())
		end

		nightmare.on_spawn_func = function()
			Resources.play_audio(APPEAR)
		end

		anim:set_state("CHARACTER_SMALL")

		anim:on_frame(5, function()
			Resources.play_audio(RISE)
		end)

		anim:on_complete(function()
			anim:set_state("CHARACTER_IDLE")

			anim:on_complete(function()
				local nightmare_x = nightmare:current_tile():x()
				local targets = Field.find_nearest_characters(nightmare, function(c)
					if c:is_team(user) then
						return false
					end

					local check_tile = c:get_tile(away, 1)

					if not check_tile or #check_tile:find_obstacles(function() return true end) > 0 then
						return false
					end

					local x = c:current_tile():x()

					if user:facing() == Direction.Left then
						return x < nightmare_x
					else
						return x > nightmare_x
					end
				end)

				if #targets == 0 then
					nightmare_escape()

					self:end_action()
					return
				end

				local target_tile = targets[1]:get_tile(away, 1)

				local movement = bn_assets.MobMoveAction.new(nightmare, "MEDIUM", function()
					return target_tile
				end)

				movement:on_end(function()
					nightmare:set_facing(targets[1]:facing_away())

					anim:set_state("ATTACK")

					anim:on_frame(7, function()
						local spawn_tile = nightmare:get_tile(facing, 1)

						if not spawn_tile then
							return
						end

						local spell = Spell.new(team)
						spell:set_facing(nightmare:facing())

						hit_props.element = Element.Sword
						spell:set_hit_props(hit_props)


						local tiles = {
							spawn_tile,
							nightmare:get_tile(Direction.join(facing, Direction.Up), 1),
							nightmare:get_tile(Direction.join(facing, Direction.Down), 1),
						}

						spell.on_update_func = function(self)
							self:attack_tiles(tiles)
						end

						spell.on_spawn_func = function()
							Resources.play_audio(SLASH)
						end

						spell:set_texture(SWORD_TEXTURE)

						local spell_anim = spell:animation()
						spell_anim:load(SWORD_ANIM_PATH)
						spell_anim:set_state("WIDE")

						spell_anim:on_complete(function()
							spell:erase()

							nightmare_escape()

							action:end_action()
						end)

						Field.spawn(spell, spawn_tile)
					end)
				end)

				nightmare:queue_action(movement)
			end)
		end)

		Field.spawn(nightmare, tile)
	end

	return action
end
