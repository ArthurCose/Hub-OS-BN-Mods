---@type fun(entity: Entity, data: _BattleNetwork5.Bugtank.Data)
local shared_init = require("../shared/entry")

---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local ATTACK_PALLETE = bn_assets.load_texture("bugtank_explosion_paralyze.palette.png")

function character_init(character)
  if character:rank() == Rank.EX then
    character:set_name("BugTnk2")
    character:set_palette("ex.palette.png")
    character:set_health(190)
    shared_init(character, {
      attack = 150,
      attack_flags = Hit.Paralyze,
      attack_palette = ATTACK_PALLETE,
      slide_time = 18,
    })
  else
    character:set_name("BugTank2")
    character:set_palette("v1.palette.png")
    character:set_health(140)
    shared_init(character, {
      attack = 100,
      attack_flags = Hit.Paralyze,
      attack_palette = ATTACK_PALLETE,
      slide_time = 20,
    })
  end
end
