---@type fun(entity: Entity, data: _BattleNetwork5.Bugtank.Data)
local shared_init = require("../shared/entry")

---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local ATTACK_PALLETE = bn_assets.load_texture("bugtank_explosion_paralyze.palette.png")

function character_init(character)
  if character:rank() == Rank.EX then
    character:set_name("BugTnk3")
    character:set_palette("ex.palette.png")
    character:set_health(110)
    shared_init(character, {
      attack = 50,
      attack_flags = Hit.None,
      attack_palette = ATTACK_PALLETE,
      slide_time = 25,
    })
  else
    character:set_name("BugTank3")
    character:set_palette("v1.palette.png")
    character:set_health(80)
    shared_init(character, {
      attack = 30,
      attack_flags = Hit.None,
      attack_palette = ATTACK_PALLETE,
      slide_time = 30,
    })
  end
end
