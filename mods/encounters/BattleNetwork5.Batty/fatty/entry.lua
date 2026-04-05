---@type fun(entity: Entity, data: _BattleNetwork5.Batty.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Fatty")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(170)
    shared_init(character, {
      attack = 120,
      attack_slide_time = 10,
      statuses = { Hit.Paralyze, Hit.Confuse },
      flight_time = 16,
      air_time = 80,
      ground_time = 20
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(140)
    shared_init(character, {
      attack = 80,
      attack_slide_time = 11,
      statuses = { Hit.Paralyze, Hit.Confuse },
      flight_time = 16,
      air_time = 80,
      ground_time = 30
    })
  end
end
