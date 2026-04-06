---@type fun(entity: Entity, data: _BattleNetwork5.Drixol.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  if character:rank() == Rank.EX then
    character:set_name("Drixol")
    character:set_palette("ex.palette.png")
    character:set_health(130)
    shared_init(character, {
      attack = 60,
      vertical_time = 11,
      horizontal_time = 18,
      idle_time = 85
    })
  else
    character:set_name("Drixol")
    character:set_palette("v1.palette.png")
    character:set_health(90)
    shared_init(character, {
      attack = 30,
      vertical_time = 12,
      horizontal_time = 20,
      idle_time = 90
    })
  end
end
