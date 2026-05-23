---@type fun(entity: Entity, data: _BattleNetwork5.Dominerd.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  if character:rank() == Rank.EX then
    character:set_name("Dominr2")
    character:set_palette("ex.palette.png")
    character:set_health(250)
    shared_init(character, {
      attack = 180,
      movement_time = 37,
      idle_time = 32,
      counterable_hold = 16,
      bite_endlag = 14,
    })
  else
    character:set_name("Dominrd2")
    character:set_palette("v1.palette.png")
    character:set_health(220)
    shared_init(character, {
      attack = 140,
      movement_time = 45,
      idle_time = 32,
      counterable_hold = 16,
      bite_endlag = 14,
    })
  end
end
