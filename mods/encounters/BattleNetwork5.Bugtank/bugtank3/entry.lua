---@type fun(entity: Entity, data: _BattleNetwork5.Bugtank.Data)
local shared_init = require("../shared/entry")

---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local ATTACK_PALLETE = bn_assets.load_texture("bugtank_explosion_reset.palette.png")

function character_init(character)
  if character:rank() == Rank.EX then
    character:set_name("BugTnk3")
    character:set_palette("ex.palette.png")
    character:set_health(290)
    shared_init(character, {
      attack = 250,
      attack_flags = Hit.Uninstall,
      attack_palette = ATTACK_PALLETE,
      slide_time = 13,
    })
  else
    character:set_name("BugTank3")
    character:set_palette("v1.palette.png")
    character:set_health(240)
    shared_init(character, {
      attack = 200,
      attack_flags = Hit.Uninstall,
      attack_palette = ATTACK_PALLETE,
      slide_time = 15,
    })
  end
end
