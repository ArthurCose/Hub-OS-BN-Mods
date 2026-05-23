---@type fun(entity: Entity, data: _BattleNetwork5.Dominerd.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  if character:rank() == Rank.EX then
    character:set_name("Dominr3")
    character:set_palette("ex.palette.png")
    character:set_health(340)
    shared_init(character, {
      attack = 260,
      movement_time = 26,
      idle_time = 16,
      counterable_hold = 13,
      bite_endlag = 12,
    })
  else
    character:set_name("Dominrd3")
    character:set_palette("v1.palette.png")
    character:set_health(290)
    shared_init(character, {
      attack = 220,
      movement_time = 30,
      idle_time = 28,
      counterable_hold = 16,
      bite_endlag = 12,
    })
  end
end
