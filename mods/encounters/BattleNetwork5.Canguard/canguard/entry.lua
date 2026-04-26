---@type fun(entity: Entity, data: _BattleNetwork5.CanGuard.Data)
local shared_init = require("../shared/entry")

function character_init(character)
  if character:rank() == Rank.EX then
    character:set_name("CanGrd")
    character:set_palette("ex.palette.png")
    character:set_health(120)
    shared_init(character, {
      attack = 40,
      guards = true,
      cursor_slide_time = 10,
      attack_cooldown = 40,
      attack_loop_endlag = 28,
    })
  else
    character:set_name("CanGuard")
    character:set_palette("v1.palette.png")
    character:set_health(60)
    shared_init(character, {
      attack = 10,
      guards = false,
      cursor_slide_time = 12,
      attack_cooldown = 46,
      attack_loop_endlag = 38,
    })
  end
end
