---@type fun(entity: Entity, data: _BattleNetwork5.Whirly.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Spiraly")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(230)
    shared_init(character, {
      attack = 250,
      slide_time = 44,
      attack_slide_time = 8
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(200)
    shared_init(character, {
      attack = 200,
      slide_time = 46,
      attack_slide_time = 10
    })
  end
end
