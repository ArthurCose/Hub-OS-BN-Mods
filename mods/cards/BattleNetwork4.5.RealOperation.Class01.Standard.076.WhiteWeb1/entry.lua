local bn_assets = require("BattleNetwork.Assets")


local AUDIO = Resources.load_audio("Web.ogg")

local spell_name = "White Web"
---@param user Entity
function card_init(user, props)
	local action = Action.new(user)
	action:set_lockout(ActionLockout.new_sequence())
	local team = user:team()

	action.on_execute_func = function(self, user)
		local amount_of_webs = 4
		local tiles = {}


		--detects previously existing webs on the field
		local previous_webs = Field.find_obstacles(function(entity)
			--all webs are named for ease of finding
			return entity:name() == spell_name
		end)

		--gets all enemy tiles
		local enemy_tiles = Field.find_tiles(function(tile)
			return tile:team() ~= team and not tile:is_edge() and tile:is_walkable()
		end)

		--subtracts the amount of already spawned webs from the total that will spawn
		if #previous_webs > 0 then
			amount_of_webs = amount_of_webs - #previous_webs
		end
		print(amount_of_webs)
		--for loop to add a random enemy tile to spawn spell
		--as well as removed it from the enemy_tiles table to avoid duplicates
		for i = 1, amount_of_webs do
			local rng = math.random(1, #enemy_tiles)
			local rngTile = enemy_tiles[rng]
			if rngTile and not rngTile:is_edge() and rngTile:is_walkable() then
				table.insert(tiles, rngTile)
				table.remove(enemy_tiles, rng)
			end
		end

		local webs = {}


		for i = 1, #tiles do
			local web = make_web(user, props, tiles[i])
			webs[#webs + 1] = web
		end

		for x = 1, #webs do
			Field.spawn(webs[x], tiles[x])
		end
	end
	return action
end

function make_web(user, props, tiles)
	local sprite = "Web.png"

	local web = Obstacle.new(Team.Other)
	web:set_facing(Direction.None)
	if tiles:state() == TileState.Grass then
		sprite = "LightWebs.png"
	end

	web:set_texture(sprite)
	web:load_animation("Web.animation")
	web:set_health(10)
	web:set_offset(2, -3)
	web:set_name(spell_name)
	web:enable_sharing_tile(true)
	web:enable_hitbox(true)

	local web_anim = web:animation()
	web_anim:set_state("SPAWN")
	web_anim:set_playback(Playback.Once)
	web_anim:on_complete(function()
		web_anim:set_state("LOOP")
		web_anim:set_playback(Playback.Loop)
	end)

	local elapsed = 0
	local total_duration = 360

	web:set_hit_props(
		HitProps.from_card(
			props,
			user:context(),
			Drag.None
		)
	)

	web.on_update_func = function(self)
		elapsed = elapsed + 1

		web:attack_tile()

		if tiles:state() == TileState.Grass then
			web:set_texture("LightWebs.png")
		else
			web:set_texture("Web.png")
		end

		if elapsed >= total_duration then
			self:erase()
		end
	end

	web.on_attack_func = function(self, entity)
		entity:apply_status(Hit.Root, 60)
		self:erase()
	end

	return web
end
