---@type fun(entity: Entity, data: _BattleNetwork5.Dominerd.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  if character:rank() == Rank.EX then
    character:set_name("Dominrd")
    character:set_palette("ex.palette.png")
    character:set_health(190)
    shared_init(character, {
      attack = 200,
      movement_time = 48,
      idle_time = 32,
      counterable_hold = 18,
      bite_endlag = 16,
    })
  else
    character:set_name("Dominerd")
    character:set_palette("v1.palette.png")
    character:set_health(160)
    shared_init(character, {
      attack = 160,
      movement_time = 60,
      idle_time = 36,
      counterable_hold = 18,
      bite_endlag = 16,
    })
  end
end
