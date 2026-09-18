---@type fun(entity: Entity, data: _BattleNetwork5.Handi.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Handi")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(100)
    shared_init(character, {
      attack = 70,
      idle_time = 34,
      bomb_health = 3,
      spawns_dud = true,
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(80)
    shared_init(character, {
      attack = 50,
      idle_time = 45,
      bomb_health = 3,
      spawns_dud = false,
    })
  end
end
