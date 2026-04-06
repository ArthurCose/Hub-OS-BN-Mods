---@type fun(entity: Entity, data: _BattleNetwork5.Drixol.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  if character:rank() == Rank.EX then
    character:set_name("Drixor")
    character:set_palette("ex.palette.png")
    character:set_health(210)
    shared_init(character, {
      attack = 120,
      vertical_time = 9,
      horizontal_time = 14,
      idle_time = 75
    })
  else
    character:set_name("Drixor")
    character:set_palette("v1.palette.png")
    character:set_health(170)
    shared_init(character, {
      attack = 90,
      vertical_time = 10,
      horizontal_time = 16,
      idle_time = 80
    })
  end
end
