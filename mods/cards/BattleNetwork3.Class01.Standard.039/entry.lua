local bn_assets = require("BattleNetwork.Assets")

---@type SwordLib
local SwordLib = require("dev.konstinople.library.sword")

local sword = SwordLib.new_sword()
sword:set_default_blade_texture(bn_assets.load_texture("sword_blades.png"))
sword:set_default_blade_animation_path(bn_assets.fetch_animation_path("sword_blades.animation"))

local SLASH_TEXTURE = bn_assets.load_texture("sword_slashes.png")
local SLASH_ANIM_PATH = bn_assets.fetch_animation_path("sword_slashes.animation")

local AUDIO = bn_assets.load_audio("sword.ogg")
local DREAM_AUDIO = bn_assets.load_audio("lifesword.ogg")

local SUCCESS_AUDIO = bn_assets.load_audio("confirm_chime.ogg")

---@type dev.konstinople.library.vari
local VariLib = require("dev.konstinople.library.vari")
local command_processor = VariLib.new_command_processor()

---@type dev.konstinople.library.vari.Command[]
local commands = {
	{
		name = "long",
		sequence = {
			{ "down" },
			{ "down", "right" },
			{ "right" }
		}
	},
	{
		name = "wide",
		sequence = {
			{ "up" },
			{ "up",   "right" },
			{ "down", "right" },
			{ "down" }
		}
	},
	{
		name = "fighter",
		sequence = {
			{ "left" },
			{ "down", "left" },
			-- { "down" }, -- removing this line makes rolling easier on keyboard
			{ "down", "right" },
			{ "right" }
		}
	},
	{
		name = "sonic",
		sequence = {
			{ "left" },
			{ "b" },
			{ "right" },
			{ "b" }
		}
	},
	-- rolling
	{
		name = "dream",
		sequence = {
			{ "down" },
			{ "down", "left" },
			{ "up",   "left" },
			{ "up",   "right" },
			{ "down", "right" },
			{ "down" }
		}
	},
	-- non rolling
	{
		name = "dream",
		sequence = {
			{ "down" },
			{ "left" },
			{ "up" },
			{ "down" }
		}
	},
	{
		name = "elemental sonic",
		sequence = {
			{ "b" },
			{},
			{ "b" },
			{ "left" },
			{ "down" },
			{ "up" }
		}
	}
}

---@param user Entity
---@param props CardProperties
---@param state string
---@param offset_list {x: number, y: number}[]
---@param slides? boolean
---@param pierces? boolean
local function spawn_attack(user, props, state, offset_list, slides, pierces)
	local spawn_tile = user:get_tile(user:facing(), 1)

	if not spawn_tile then return end

	local slash = Spell.new(user:team())
	slash:set_facing(user:facing())
	slash:set_texture(SLASH_TEXTURE)

	if state == "SONIC_FIRE" then props.secondary_element = Element.Fire end
	if state == "SONIC_AQUA" then props.secondary_element = Element.Aqua end
	if state == "SONIC_ELEC" then props.secondary_element = Element.Elec end
	if state == "SONIC_WOOD" then props.secondary_element = Element.Wood end

	local anim = slash:animation()

	anim:load(SLASH_ANIM_PATH)
	anim:set_state(state)

	if slides then
		anim:set_playback(Playback.Loop)
	else
		anim:on_complete(function()
			slash:delete()
		end)
	end

	slash.can_move_to_func = function()
		return pierces == true or slides == true
	end

	local hit_props =
			HitProps.from_card(
				props,
				user:context(),
				Drag.None
			)

	local attack_spell = Spell.new(user:team())
	attack_spell:set_hit_props(hit_props)

	attack_spell.on_collision_func = function(self, other)
		if not pierces then
			slides = false
		end
		if slides and not pierces then slash:delete() end
	end

	---@type Entity?
	local cross_hitbox

	if state == "CROSS" then
		hit_props.flags = hit_props.flags & ~Hit.Flash

		cross_hitbox = Spell.new()
		cross_hitbox:set_hit_props(hit_props)
		Field.spawn(cross_hitbox, spawn_tile)
	end

	local slid = false
	slash.on_update_func = function(self)
		local own_tile = self:current_tile()

		if not attack_spell:deleted() then
			if cross_hitbox then
				cross_hitbox:attack_tile(own_tile)
			end

			attack_spell:attack_tile(own_tile)

			for index, value in ipairs(offset_list) do
				local attack_tile = own_tile:get_tile(self:facing(), value.x)
				attack_tile = attack_tile and attack_tile:get_tile(Direction.Down, value.y)

				if attack_tile ~= nil then
					attack_spell:attack_tile(attack_tile)
				end
			end

			if not slides then
				attack_spell:delete()
			end
		end

		if own_tile:is_edge() then return self:delete() end

		if slides and not self:is_moving() then
			self:slide(own_tile:get_tile(self:facing(), 1), 4, function()
				slid = true
			end)
		elseif not slides and not self:is_moving() and slid then
			self:delete()
		end
	end

	slash.on_delete_func = function(self)
		self:erase()
		attack_spell:delete()

		if cross_hitbox then
			cross_hitbox:delete()
		end
	end

	Field.spawn(slash, spawn_tile)
	Field.spawn(attack_spell, user:current_tile())
end

function card_init(user, props)
	return command_processor:create_action(user, commands, function(command)
		local attack_name

		if command then
			attack_name = command.name
			Resources.play_audio(SUCCESS_AUDIO)
		end

		if attack_name == "wide" then
			user:queue_action(sword:create_action(user, function()
				spawn_attack(user, props, "WIDE",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					}
				)

				Resources.play_audio(AUDIO)
			end))
		elseif attack_name == "sonic" then
			user:queue_action(sword:create_action(user, function()
				spawn_attack(user, props, "SONIC",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))

			user:queue_action(sword:create_action(user, function()
				spawn_attack(user, props, "SONIC",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))

			user:queue_action(sword:create_action(user, function()
				spawn_attack(user, props, "SONIC",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))
		elseif attack_name == "long" then
			user:queue_action(sword:create_action(user, function()
				spawn_attack(user, props, "LONG",
					{
						{ x = 1, y = 0 }
					}
				)

				Resources.play_audio(AUDIO)
			end))
		elseif attack_name == "dream" then
			user:queue_action(sword:create_action(user, function()
				spawn_attack(user, props, "DREAM",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 },
						{ x = 1, y = -1 },
						{ x = 1, y = 0 },
						{ x = 1, y = 1 },
					}
				)

				Resources.play_audio(DREAM_AUDIO)
			end))
		elseif attack_name == "fighter" then
			user:queue_action(sword:create_action(user, function()
				spawn_attack(user, props, "BIG", {
					{ x = 1, y = 0 },
					{ x = 2, y = 0 }
				})

				Resources.play_audio(AUDIO)
			end))
		elseif attack_name == "elemental sonic" then
			user:queue_action(sword:create_action(user, function()
				props.hit_flags = props.hit_flags & ~Hit.Flash
				spawn_attack(user, props, "SONIC_FIRE",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))

			user:queue_action(sword:create_action(user, function()
				spawn_attack(user, props, "SONIC_AQUA",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))

			user:queue_action(sword:create_action(user, function()
				spawn_attack(user, props, "SONIC_ELEC",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))

			user:queue_action(sword:create_action(user, function()
				props.hit_flags = props.hit_flags | Hit.Flash
				spawn_attack(user, props, "SONIC_WOOD",
					{
						{ x = 0, y = -1 },
						{ x = 0, y = 1 }
					},
					true, false
				)

				Resources.play_audio(AUDIO)
			end))
		else
			user:queue_action(sword:create_action(user, function()
				spawn_attack(user, props, "DEFAULT", {})

				Resources.play_audio(AUDIO)
			end))
		end
	end)
end
