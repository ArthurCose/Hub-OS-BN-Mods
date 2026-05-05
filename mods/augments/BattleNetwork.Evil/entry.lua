---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local BODY_COLOR = Color.new(200, 200, 200)

---@param color Color
local function is_black(color)
  return color.r == 0 and color.g == 0 and color.b == 0 and color.a == 255
end

---@param sprite Sprite
local function is_sprite_color_unmodified(sprite)
  return sprite:color_mode() == ColorMode.Add and is_black(sprite:color())
end

function augment_init(augment)
  local owner = augment:owner()
  local player_sprite = owner:sprite()

  local color_func = function()
    if is_sprite_color_unmodified(player_sprite) then
      player_sprite:set_color_mode(ColorMode.Multiply)
      player_sprite:set_color(BODY_COLOR)
    end
  end

  local color_component = owner:create_component(Lifetime.Scene)
  color_component.on_update_func = color_func
  color_func()

  -- blocked from using KARMA: GOOD chips
  owner:add_aux_prop(AuxProp.new()
    :require_card_tag("KARMA: GOOD")
    :intercept_card(function()
      local elevation = owner:height() + 8

      local poof = bn_assets.ParticlePoof.new("BIG_PURPLE")
      poof:set_elevation(elevation)
      Field.spawn(poof, owner:current_tile())


      local rise_component = poof:create_component(Lifetime.Battle)
      rise_component.on_update_func = function()
        elevation = elevation + 1
        poof:set_elevation(elevation)
      end

      return nil
    end)
  )
end
