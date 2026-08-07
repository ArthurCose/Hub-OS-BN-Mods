local BLAST_TEXTURE = Resources.load_texture("blast.png")

---@param augment Augment
function augment_init(augment)
  local owner = augment:owner()
  local positive = 0
  local negative = 0

  -- Chips will deal 25% more damage!
  local dmgBoost = AuxProp.new()
    :increase_card_multiplier(0.25)

  -- Chips will deal 25% less damage!
  local dmgLoss = AuxProp.new()
  :increase_card_multiplier(-0.25)

  -- Reduces damage by 25%
  local defBoost = AuxProp.new()
	:decrease_hit_damage("DAMAGE * 0.25")

  -- Shoot a that scales with charge time on the next CS.
  local shoota = AuxProp.new()
  :require_action(ActionType.Charged)
  :intercept_action(function(action)
    create_projectile(owner, owner:current_tile())
    return action
  end)

  ---@type fun(owner: owner)[]
  local EFFECTS_A = {
    function(owner)
      if positive ~= 1 then
        owner:current_tile():set_state(TileState.Holy)
        positive = 1
      else
        positive = 0
      end
    end,
    function(owner)
      if positive ~= 2 then
          owner:current_tile():set_state(TileState.SalveLDR)
        positive = 2
      else
        positive = 0
      end
    end,
    function(owner)
      if positive ~= 3 then
          owner:apply_status(Hit.RegenLDR, 80)
        positive = 3
      else
        positive = 0
      end
    end,
    function(owner)
      if positive ~= 4 then
          owner:boost_hand_size(1)
        positive = 4
      else
        owner:boost_hand_size(-1)
        positive = 0
      end
    end,
    function(owner)
      if positive ~= 5 then
        owner:add_aux_prop(dmgBoost)
        positive = 5
      else
        owner:remove_aux_prop(dmgBoost)
        positive = 0
      end
    end,
    function(owner)
      if positive ~= 6 then
        owner:add_aux_prop(shoota)
        positive = 6
      else
        owner:remove_aux_prop(shoota)
        positive = 0
      end
    end,
    function(owner)
      if positive ~= 7 then
        owner:add_aux_prop(defBoost)
        positive = 7
      else
        owner:remove_aux_prop(defBoost)
        positive = 0
      end
    end
  }

  local EFFECTS_B = {
    function(owner)
      if negative ~= 1 then
        owner:apply_status(Hit.SleepLDR, 90)
        negative = 1
      else
        negative = 0
      end
    end,
    function(owner)
      if negative ~= 2 then
        owner:boost_augment("BattleNetwork6.Bugs.BattleHPBug", 2)
        negative = 2
      else
        owner:boost_augment("BattleNetwork6.Bugs.BattleHPBug", -2)
        negative = 0
      end
    end,
    function(owner)
      if negative ~= 3 then
        owner:boost_augment("BattleNetwork6.Bugs.CustomHPBug", 1)
        negative = 3
      else
        owner:boost_augment("BattleNetwork6.Bugs.CustomHPBug", -1)
        negative = 0
      end
    end,
    function(owner)
      if negative ~= 4 then
        owner:boost_augment("BattleNetwork6.Bugs.BusterBug", 1)
        negative = 4
      else
        owner:boost_augment("BattleNetwork6.Bugs.BusterBug", -1)
        negative = 0
      end
    end,
    function(owner)
      if negative ~= 5 then
        owner:apply_status(Hit.PoisonLDR, 360)
        negative = 5
      else
        negative = 0
      end
    end,
    function(owner)
      if negative ~= 6 then
        owner:current_tile():set_state(TileState.Poison)
        negative = 6
      else
        negative = 0
      end
    end,
    function(owner)
      if negative ~= 7 then
        owner:add_aux_prop(dmgLoss)
        negative = 7
      else
        owner:remove_aux_prop(dmgLoss)
        negative = 0
      end
    end
  }

  ---@param owner owner
  local function apply_random_effect(owner, effects)
    effects[math.random(#effects)](owner)
  end

  ---@param owner owner
  local function removeP_random_effect(owner, effects)
    effects[positive](owner)
  end

  ---@param owner owner
  local function removeN_random_effect(owner, effects)
    effects[negative](owner)
  end

  local component = owner:create_component(Lifetime.CardSelectOpen)
  component.on_update_func = function()
    -- Effects that occur every turn
    if positive ~= 0 then
      removeP_random_effect(owner, EFFECTS_A)
    end

    if negative ~= 0 then
      removeN_random_effect(owner, EFFECTS_B)
    end    

    -- Positive effects
    apply_random_effect(owner, EFFECTS_A)
    -- Negative effects
    apply_random_effect(owner, EFFECTS_B)

  end

  augment.on_delete_func = function()
    component:eject()
  end
end

function create_projectile(user, tile)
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
    if spell:current_tile():is_edge() and self._slide_started then
      self:delete()
    end

    -- Obtain the destination tile.
    local dest = self:get_tile(spell:facing(), 1)

    -- Only slide if we haven't hit anything yet
    --Slide to the next tile at 5 frames per tile. It's meant to be fast.
    self:slide(dest, 6, function() self.slide_started = true end)
  end

  spell.on_collision_func = function(self, other)
    spell:delete()
  end

  -- Just return true so that no panel blocks it. Let it hit an enemy.
  spell.can_move_to_func = function(tile) return true end

  Field.spawn(spell, tile)
end