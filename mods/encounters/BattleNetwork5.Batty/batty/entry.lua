---@type fun(entity: Entity, data: _BattleNetwork5.Batty.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Batty")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(110)
    shared_init(character, {
      attack = 50,
      attack_slide_time = 12,
      statuses = { Hit.Paralyze, Hit.Confuse },
      flight_time = 20,
      air_time = 80,
      ground_time = 30
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(80)
    shared_init(character, {
      attack = 20,
      attack_slide_time = 14,
      statuses = {},
      flight_time = 20,
      air_time = 80,
      ground_time = 30
    })
  end
end
