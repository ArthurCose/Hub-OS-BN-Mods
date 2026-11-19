local bn_assets = require("BattleNetwork.Assets")
local TEXTURE = bn_assets.load_texture("panelgrab.png")
local ANIMATION_PATH = bn_assets.fetch_animation_path("panelgrab.animation")

local SUMMON_SFX = Resources.load_audio("orb_summon.ogg")
local BUZZ_SFX = Resources.load_audio("orb_buzz.ogg")
local TRAVEL_SFX = Resources.load_audio("orb_travel.ogg")

---@param user Entity
function card_init(user, props)
	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())

	local i = 0
	local step = action:create_step()
	step.on_update_func = function()
		i = i + 1

		if i == 80 then
			step:complete_step()
		end
	end

	local team_to_set = Team.Blue
	if user:team() == Team.Blue then team_to_set = Team.Red end

	local anim_state = "FALL"
	local boost = 10
	if props.short_name == "DblPoint" then
		anim_state = "FALL_ORANGE"
		boost = 20
	end

	local orb_count = 0

	local function create_and_spawn_orb(tile)
		local orb = Artifact.new()
		local orb_sprite = orb:sprite()
		local orb_anim = orb:animation()

		orb_sprite:set_texture(TEXTURE)

		orb_anim:load(ANIMATION_PATH)
		orb_anim:set_state("GRAB")
		orb_anim:on_complete(function()
			Resources.play_audio(BUZZ_SFX)
			tile:set_team(team_to_set, Direction.reverse(tile:facing()))
			orb_anim:set_state(anim_state)
			orb_anim:set_playback(Playback.Loop)
		end)

		local wait = 20
		local rise = 5
		local delete_timer = 6
		local target_tile = user:current_tile()
		orb.on_update_func = function(orb)
			if delete_timer == 0 then
				orb:delete()
				return
			end

			if orb_anim:state() == "GRAB" then return end

			if orb:current_tile() == target_tile then
				delete_timer = delete_timer - 1
				return
			end

			rise = rise - 1
			if rise > 0 then
				orb:set_elevation(orb:elevation() + 4)
			end

			wait = wait - 1

			if wait > 0 then
				return
			end

			if orb:is_sliding() == true then return end
			orb:slide(target_tile, 12)
		end

		orb.can_move_to_func = function()
			return true
		end

		orb.on_delete_func = function(self)
			orb_count = orb_count + 1
			Resources.play_audio(TRAVEL_SFX)
			self:erase()
		end

		Field.spawn(orb, tile)
	end

	action.on_execute_func = function()
		local team = user:team()
		local direction = user:facing()

		local user_tile = user:current_tile()

		local x = user_tile:x()
		local y = user_tile:y()

		local tile_list = Field.find_tiles(function(tile)
			-- Must be same team
			if tile:team() ~= team then return false end

			-- Must be at the edge of our area.
			local check_tile = tile:get_tile(direction, 1)
			if check_tile and check_tile:team() == team then return false end

			-- Can't give up our last column
			check_tile = tile:get_tile(Direction.reverse(tile:facing()), 1)
			if check_tile and check_tile:is_edge() then return false end

			-- If facing left, must be a lesser X value (moving towards left edge of field)
			if direction == Direction.Left and tile:x() > x then return false end

			-- If facing right, must be a greater X value (moving towards right edge of field)
			if direction == Direction.Right and tile:x() < x then return false end

			-- If it's on the same column, we can't use the tile we're on, so exclude that one.
			if x == tile:x() then return tile:y() ~= y end

			-- Can't use broken/permahole panels.
			if not tile:is_walkable() then return false end

			-- We're good to go.
			return true
		end)

		Resources.play_audio(SUMMON_SFX)

		for index = 1, #tile_list, 1 do
			create_and_spawn_orb(tile_list[index])
		end
	end

	action.on_action_end_func = function()
		local card = user:field_card(1)
		if card == nil then return end
		if card.can_boost == true then
			card.damage = card.damage + (boost * orb_count)
			card.boosted_damage = card.boosted_damage + (boost * orb_count)
			user:set_field_card(1, card)
		end
	end

	return action
end
