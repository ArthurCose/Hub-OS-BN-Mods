---@type fun(entity: Entity, data: _BattleNetwork5.Drixol.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  if character:rank() == Rank.EX then
    character:set_name("Drixa")
    character:set_palette("ex.palette.png")
    character:set_health(300)
    shared_init(character, {
      attack = 200,
      vertical_time = 7,
      horizontal_time = 10,
      idle_time = 65
    })
  else
    character:set_name("Drixa")
    character:set_palette("v1.palette.png")
    character:set_health(260)
    shared_init(character, {
      attack = 160,
      vertical_time = 8,    -- 7-8
      horizontal_time = 12, -- 12-13
      idle_time = 70
    })
  end
end
