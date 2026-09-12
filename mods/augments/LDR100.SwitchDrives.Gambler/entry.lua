---@type BattleNetwork.Assets
local bn_assets = require("BattleNetwork.Assets")

local PANELGRAB_TEXTURE = bn_assets.load_texture("panelgrab.png")
local PANELGRAB_ANIM = bn_assets.fetch_animation_path("panelgrab.animation")
local PANEL_SFX = bn_assets.load_audio("panel_change_finish.ogg")


local BLAST_TEXTURE = Resources.load_texture("blast.png")

---@param augment Augment
function augment_init(augment)
  local player = augment:owner()
  local positive = 0
  local negative = 0
  local rand_state = {
    TileState.Normal, TileState.Broken, TileState.Cracked, TileState.Poison, TileState.Holy,
    TileState.SwordLDR, TileState.ShieldLDR, TileState.SalveLDR, TileState.Volcano,
    TileState.Eclipse, TileState.Sol, TileState.SwordTrap, TileState.Sand, TileState.EatenArea
  }
  -- Chips will deal 25% more damage!
  local dmgBoost = AuxProp.new()
      :increase_card_multiplier(0.25)

  -- Chips will deal 25% less damage!
  local dmgLoss = AuxProp.new()
      :increase_card_multiplier(-0.25)

  local function tile_effect(tile)
    local artifact = Artifact.new()
    artifact:set_texture(PANELGRAB_TEXTURE)
    artifact:set_facing(player:facing())
    artifact:sprite():set_layer(-1)

    local anim = artifact:animation()
    anim:load(PANELGRAB_ANIM)
    anim:set_state("GRAB")
    anim:on_complete(function()
      artifact:erase()
    end)
    Resources.play_audio(PANEL_SFX, AudioBehavior.NoOverlap)
    Field.spawn(artifact, tile)
  end

  local function create_projectile(user, tile)
    local spell = Spell.new(user:team())
    spell:set_facing(user:facing())
    local dmg = user:attack_level() * 2
    if user:calculate_charge_time() >= 25 and user:calculate_charge_time() < 70 then
      dmg = user:attack_level() * 5
    elseif user:calculate_charge_time() > 70 and user:calculate_charge_time() < 110 then
      dmg = user:attack_level() * 8
    elseif user:calculate_charge_time() >= 110 and user:calculate_charge_time() < 150 then
      dmg = user:attack_level() * 10
    elseif user:calculate_charge_time() >= 150 then
      dmg = user:attack_level() * 15
    end
    spell:set_hit_props(HitProps.new(dmg, Hit.Flinch, Element.None, user:context()))
    spell:set_texture(BLAST_TEXTURE)

    -- Use layering to draw on top of enemies
    local sprite = spell:sprite()
    sprite:set_layer(-1)

    -- obtain and set up the animatino so it knows how to draw
    -- instead of just using the entire sprite sheet
    local animation = spell:animation()
    animation:load("blast.animation")
    animation:set_state("DEFAULT")

    local origin = user:sprite():origin()
    local fire_x = origin.x * 0.3
    local fire_y = -user:height() * 0.6

    spell:set_offset(fire_x, fire_y)

    -- Determine if we hit anything
    spell.on_update_func = function(self)
      -- deal damage.
      spell:attack_tile()

      -- If the tile is an edge and we're moving, say goodbye
      if spell:current_tile():is_edge() then
        self:delete()
      end

      -- Obtain the destination tile.
      local dest = self:get_tile(spell:facing(), 1)

      -- Only slide if we haven't hit anything yet
      --Slide to the next tile at 5 frames per tile. It's meant to be fast.
      self:slide(dest, 6)
    end

    spell.on_collision_func = function(self, other)
      spell:delete()
    end

    Field.spawn(spell, tile)
  end


  -- Shoot a that scales with charge time on the next CS.
  local shoota = AuxProp.new()
      :require_action(ActionType.Charged)
      :intercept_action(function(action)
        create_projectile(player, player:current_tile())
        return action
      end)

  ---@type fun(player: player)[]
  local EFFECTS_A = {
    function(player)
      if positive ~= 1 then
        player:current_tile():set_state(TileState.Holy)
        positive = 1
      else
        positive = 0
      end
    end,
    function(player)
      if positive ~= 2 then
        player:current_tile():set_state(TileState.SalveLDR)
        positive = 2
      else
        positive = 0
      end
    end,
    function(player)
      if positive ~= 3 then
        player:apply_status(Hit.RegenLDR, 80)
        positive = 3
      else
        positive = 0
      end
    end,
    function(player)
      if positive ~= 4 then
        player:boost_hand_size(1)
        positive = 4
      else
        player:boost_hand_size(-1)
        positive = 0
      end
    end,
    function(player)
      if positive ~= 5 then
        player:add_aux_prop(dmgBoost)
        positive = 5
      else
        player:remove_aux_prop(dmgBoost)
        positive = 0
      end
    end,
    function(player)
      if positive ~= 6 then
        player:add_aux_prop(shoota)
        positive = 6
      else
        player:remove_aux_prop(shoota)
        positive = 0
      end
    end,
    function(player)
      if positive ~= 7 then
        player:apply_status(Hit.VeilLDR, 1)
        positive = 7
      else
        positive = 0
      end
    end,
    function(player)
      if positive ~= 8 then
        Field.find_tiles(function(tile)
          if not tile or tile:is_edge() then return false end
          if player:team() ~= Team.Other then
            if tile:team() ~= player:team() then
              tile:set_state(rand_state[math.random(#rand_state)])
              tile_effect(tile)
            end
          else
            tile:set_state(rand_state[math.random(#rand_state)])
            tile_effect(tile)
          end
          return false
        end)
        positive = 8
      else
        positive = 0
      end
    end
  }

  local EFFECTS_B = {
    function(player)
      if negative ~= 1 then
        player:apply_status(Hit.SleepLDR, 90)
        negative = 1
      else
        negative = 0
      end
    end,
    function(player)
      if negative ~= 2 then
        player:boost_augment("BattleNetwork6.Bugs.BattleHPBug", 2)
        negative = 2
      else
        player:boost_augment("BattleNetwork6.Bugs.BattleHPBug", -2)
        negative = 0
      end
    end,
    function(player)
      if negative ~= 3 then
        player:boost_augment("BattleNetwork6.Bugs.CustomHPBug", 1)
        negative = 3
      else
        player:boost_augment("BattleNetwork6.Bugs.CustomHPBug", -1)
        negative = 0
      end
    end,
    function(player)
      if negative ~= 4 then
        player:boost_augment("BattleNetwork6.Bugs.BusterBug", 1)
        negative = 4
      else
        player:boost_augment("BattleNetwork6.Bugs.BusterBug", -1)
        negative = 0
      end
    end,
    function(player)
      if negative ~= 5 then
        player:apply_status(Hit.PoisonLDR, 360)
        negative = 5
      else
        negative = 0
      end
    end,
    function(player)
      if negative ~= 6 then
        player:current_tile():set_state(TileState.Poison)
        negative = 6
      else
        negative = 0
      end
    end,
    function(player)
      if negative ~= 7 then
        player:add_aux_prop(dmgLoss)
        negative = 7
      else
        player:remove_aux_prop(dmgLoss)
        negative = 0
      end
    end,
    function(player)
      if negative ~= 8 then
        Field.find_tiles(function(tile)
          if not tile or tile:is_edge() then return false end
          if player:team() ~= Team.Other then
            if tile:team() == player:team() then
              tile:set_state(rand_state[math.random(#rand_state)])
              tile_effect(tile)
            end
          else
            tile:set_state(rand_state[math.random(#rand_state)])
            tile_effect(tile)
          end
          return false
        end)
        negative = 8
      else
        negative = 0
      end
    end
  }

  ---@param player player
  local function apply_random_effect(player, effects)
    effects[math.random(#effects)](player)
  end

  ---@param player player
  local function removeP_random_effect(player, effects)
    effects[positive](player)
  end

  ---@param player player
  local function removeN_random_effect(player, effects)
    effects[negative](player)
  end

  local component = player:create_component(Lifetime.CardSelectOpen)
  component.on_update_func = function()
    -- Effects that occur every turn
    if positive ~= 0 then
      removeP_random_effect(player, EFFECTS_A)
    end

    if negative ~= 0 then
      removeN_random_effect(player, EFFECTS_B)
    end

    -- Positive effects
    apply_random_effect(player, EFFECTS_A)
    -- Negative effects
    apply_random_effect(player, EFFECTS_B)
  end

  augment.on_delete_func = function()
    component:eject()
  end
end
