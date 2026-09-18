---@type fun(entity: Entity, data: _BattleNetwork5.Handi.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Handum")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(220)
    shared_init(character, {
      attack = 200,
      idle_time = 18,
      bomb_health = 10,
      spawns_dud = true,
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(180)
    shared_init(character, {
      attack = 160,
      idle_time = 20,
      bomb_health = 10,
      spawns_dud = true,
    })
  end
end
