---@type fun(entity: Entity, data: _BattleNetwork5.Draggin.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Draggin")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(160)
    shared_init(character, {
      attack = 60,
      idle_time = 28,
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(120)
    shared_init(character, {
      attack = 30,
      idle_time = 30,
    })
  end
end
