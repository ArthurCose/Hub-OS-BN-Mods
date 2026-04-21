---@type fun(entity: Entity, data: _BattleNetwork5.Whirly.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Swirly")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(170)
    shared_init(character, {
      attack = 140,
      slide_time = 52,
      attack_slide_time = 12
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(140)
    shared_init(character, {
      attack = 80,
      slide_time = 48,
      attack_slide_time = 14
    })
  end
end
