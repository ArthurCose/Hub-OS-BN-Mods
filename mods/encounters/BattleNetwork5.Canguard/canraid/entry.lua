---@type fun(entity: Entity, data: _BattleNetwork5.CanGuard.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  character:set_name("CanRaid")

  if character:rank() == Rank.EX then
    character:set_palette("ex.palette.png")
    character:set_health(180)
    shared_init(character, {
      attack = 100,
      guards = true,
      cursor_slide_time = 10,
      attack_cooldown = 30,
      attack_loop_endlag = 18,
    })
  else
    character:set_palette("v1.palette.png")
    character:set_health(150)
    shared_init(character, {
      attack = 70,
      guards = true,
      cursor_slide_time = 10,
      attack_cooldown = 36,
      attack_loop_endlag = 18,
    })
  end
end
