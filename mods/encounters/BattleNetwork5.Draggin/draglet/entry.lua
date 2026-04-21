---@type fun(entity: Entity, data: _BattleNetwork5.Draggin.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Draglet")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(260)
    shared_init(character, {
      attack = 140,
      idle_time = 22,
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(200)
    shared_init(character, {
      attack = 100,
      idle_time = 24,
    })
  end
end
