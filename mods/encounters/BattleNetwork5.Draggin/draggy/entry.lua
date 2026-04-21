---@type fun(entity: Entity, data: _BattleNetwork5.Draggin.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Draggy")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(340)
    shared_init(character, {
      attack = 220,
      idle_time = 16,
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(300)
    shared_init(character, {
      attack = 180,
      idle_time = 18,
    })
  end
end
