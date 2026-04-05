---@type fun(entity: Entity, data: _BattleNetwork5.Batty.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Gnarly")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(240)
    shared_init(character, {
      attack = 200,
      attack_slide_time = 8,
      statuses = { Hit.Paralyze, Hit.Confuse },
      flight_time = 10,
      air_time = 80,
      ground_time = 20
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(200)
    shared_init(character, {
      attack = 160,
      attack_slide_time = 9,
      statuses = { Hit.Paralyze, Hit.Confuse },
      flight_time = 12,
      air_time = 80,
      ground_time = 30
    })
  end
end
