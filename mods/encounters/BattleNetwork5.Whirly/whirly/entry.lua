---@type fun(entity: Entity, data: _BattleNetwork5.Whirly.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Whirly")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(110)
    shared_init(character, {
      attack = 50,
      slide_time = 56,
      attack_slide_time = 16
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(90)
    shared_init(character, {
      attack = 20,
      slide_time = 60,
      attack_slide_time = 18
    })
  end
end
