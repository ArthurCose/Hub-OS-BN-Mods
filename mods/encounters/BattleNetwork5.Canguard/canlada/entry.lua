---@type fun(entity: Entity, data: _BattleNetwork5.CanGuard.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("Canlada")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(280)
    shared_init(character, {
      attack = 200,
      guards = true,
      cursor_slide_time = 5,
      attack_cooldown = 20,
      attack_loop_endlag = 10,
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(230)
    shared_init(character, {
      attack = 150,
      guards = true,
      cursor_slide_time = 5,
      attack_cooldown = 26,
      attack_loop_endlag = 10,
    })
  end
end
