---@class BattleNetwork.PlayerSkins
local Lib = {}

---@class BattleNetwork.PlayerSkins.Skins
---@field private _skins BattleNetwork.PlayerSkins.SkinOptions[]
local Skins = {}
Skins.__index = Skins

---@class BattleNetwork.PlayerSkins.SkinOptions
---@field texture string? falls back to the base texture when excluded
---@field animation_path string? falls back to the base animation when excluded
---@field palette string? falls back to the base palette when excluded

---@param options BattleNetwork.PlayerSkins.SkinOptions
function Skins:add_skin(options)
  self._skins[#self._skins + 1] = options
end

local INPUT_TESTS = {
  { Input.Held.Left,  Input.Held.Special },
  { Input.Held.Up,    Input.Held.FaceLeft, Input.Held.FaceRight },
  { Input.Held.Right, Input.Held.Cancel },
  { Input.Held.Down },
}

---@param player Entity
---@param callback? fun(alternate_index: number?)
function Skins:apply_on_input(player, callback)
  local input_component = player:create_component(Lifetime.Scene)
  local end_component = player:create_component(Lifetime.CardSelectOpen)

  input_component.on_update_func = function()
    local skin_index

    for i, inputs in ipairs(INPUT_TESTS) do
      for _, query in ipairs(inputs) do
        if player:input_has(query) then
          skin_index = math.min(i, #self._skins)
          break
        end
      end
    end

    if not skin_index or skin_index == 0 then
      return
    end

    input_component:eject()
    end_component:eject()

    local skin = self._skins[skin_index]

    if skin.texture then
      player:set_texture(skin.texture)
    end

    if skin.animation_path then
      player:load_animation(skin.animation_path)
    end

    if skin.palette then
      player:set_palette(skin.palette)
    end

    if callback then
      callback(skin_index)
    end
  end

  end_component.on_update_func = function()
    end_component:eject()
    input_component:eject()

    if callback then
      callback()
    end
  end
end

---@return BattleNetwork.PlayerSkins.Skins
function Lib.new_skins()
  local skins = {
    _skins = {}
  }
  setmetatable(skins, Skins)

  return skins
end

return Lib
