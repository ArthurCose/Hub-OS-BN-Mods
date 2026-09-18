---@type fun(entity: Entity, data: _BattleNetwork5.Handi.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Hando")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(150)
    shared_init(character, {
      attack = 120,
      idle_time = 22,
      bomb_health = 5,
      spawns_dud = true,
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(120)
    shared_init(character, {
      attack = 90,
      idle_time = 24,
      bomb_health = 5,
      spawns_dud = true,
    })
  end
end
