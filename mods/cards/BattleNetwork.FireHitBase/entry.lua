local bn_assets = require("BattleNetwork.Assets")

local audio = bn_assets.load_audio("firehit1.ogg")

local TEXTURE = bn_assets.load_texture("fire_hit.png")
local ANIM_PATH = bn_assets.fetch_animation_path("fire_hit.animation")

function card_init(user, props)
	local action = Action.new(user, "CHARACTER_IDLE")

	local function create_and_spawn_spell()
		local targets = Field.find_nearest_characters(user, function(c)
			return (user:is_team(c:team()) and user:team() == Team.Other) or not user:is_team(c:team())
		end)

		if #targets == 0 then return end

		local target = targets[1]

		local tile = target:current_tile()
		local user_tile = user:current_tile()
		local facing = user:facing()
		local xdist = 3

		if facing == Direction.Left then xdist = -3 end

		local x = math.min(user_tile:x() + xdist, tile:x())
		local y = tile:y()

		local spawn_tile = Field.tile_at(x, y)

		local spell = Spell.new(user:team())

		spell:set_facing(facing)

		spell:set_hit_props(HitProps.from_card(props, user:context()))

		spell:set_texture(TEXTURE)

		local spell_anim = spell:animation()

		spell_anim:load(ANIM_PATH)

		spell_anim:set_state("DEFAULT")

		spell_anim:on_complete(function()
			spell:erase()
		end)

		spell.on_spawn_func = function()
			Resources.play_audio(audio)
		end

		spell.on_update_func = function(self)
			self:attack_tile()
		end

		Field.spawn(spell, spawn_tile)
	end

	action:set_lockout(ActionLockout.new_async(20))

	local timer = 15
	local user_tile;

	action.on_execute_func = function()
		user_tile = user:current_tile()
	end

	action.on_update_func = function(self)
		timer = timer - 1

		if timer > 0 then return end

		create_and_spawn_spell()

		self:end_action()
	end
	return action
end
