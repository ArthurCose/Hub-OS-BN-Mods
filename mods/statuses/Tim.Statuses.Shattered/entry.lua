local TEXTURE = Resources.load_texture("shattered.png")

local MAX_STACKS = 4
local BREAK_THRESHOLD = 60    -- Break hits must deal AT LEAST this to consume a stack / get the bonus
local FROZEN_STACK_COST = 4   -- stacks a qualifying Break hit consumes while Frozen (1 otherwise)
local REAPPLY_STACK_GAIN = 2  -- stacks gained (capped at MAX_STACKS) when Shattered is re-applied
local PROC_DURATION_GAIN = 120  -- frames added to the status each time a hit procs it (2s at 60fps)

-- Break-damage bonus scales inversely with remaining stacks (target gets more
-- brittle as it shatters). Linear from AT_FULL (MAX_STACKS) to AT_LOW (1 stack).
local BREAK_BONUS_AT_FULL = 0.13  -- +13% Break damage at MAX_STACKS
local BREAK_BONUS_AT_LOW  = 0.40  -- +40% Break damage at 1 stack
local FROZEN_BONUS_FLOOR  = 0.40  -- while Frozen, at least +33% (matches the 1-stack bonus)

-- Icon opacity range (0-1 fraction). Full at MAX_STACKS, MIN at 0 stacks.
local ICON_MIN_OPACITY = 0.15
local ICON_MAX_OPACITY = 1.0

function status_init(status)
  local entity = status:owner()

  local stacks = MAX_STACKS
  local vuln_auxes = {}      -- vulnerability AuxProps (Break + PierceGuard); % scales with stacks
  local guard_timer = 0      -- prevents a single multi-hit frame from eating several stacks
  local end_timer = -1       -- when >= 0, counts down to ending the status (lets last burst play)
  local bursts = {}          -- expanding/fading icon copies spawned when a stack breaks
  local INITIAL_DURATION = status:remaining_time()  -- full duration, for refresh on re-apply

  local BURST_FRAMES = 10
  local BURST_MAX_SCALE = 1.8

  -- Overhead shattered icon
  local icon = entity:create_node()
  icon:set_texture(TEXTURE)
  icon:set_offset(0, -entity:height() - 10)
  icon:set_layer(-1)
  icon:set_never_flip(true)

  local anim = Animation.new()
  anim:load("shattered.animation")
  anim:set_state("SHATTERED")
  anim:set_playback(Playback.Loop)
  anim:apply(icon)
  icon:set_color_mode(ColorMode.Multiply)  -- so the per-stack fade doesn't wash out to white
  icon:set_color(Color.new(255, 255, 255, 255))  -- start at full/normal color

  -- Static top icon: stays crisp/full-opacity in front of everything, so the
  -- scaling burst reads as expanding out from behind it when a stack breaks.
  local top_icon = entity:create_node()
  top_icon:set_texture(TEXTURE)
  top_icon:set_offset(0, -entity:height() - 10)
  top_icon:set_layer(-3)  -- more negative = in front of icon(-1) and bursts(-2)
  top_icon:set_never_flip(true)

  local top_anim = Animation.new()
  top_anim:load("shattered.animation")
  top_anim:set_state("SHATTERED")
  top_anim:set_playback(Playback.Loop)
  top_anim:apply(top_icon)
  top_icon:set_color_mode(ColorMode.Multiply)  -- so alpha fades without washing to white
  top_icon:set_color(Color.new(255, 255, 255, 255))

  local base_scale = 0.7  -- 20% smaller than the previous 0.8

  -- The vulnerability: the target takes increased damage (scaling with how shattered
  -- it is, floored higher while Frozen) from Break hits AND anything flagged
  -- PierceGuard. Rebuilt only when the expression string changes.
  local vuln_expr = nil  -- current math expression, so we only rebuild on change
  local function clear_vuln_auxes()
    for _, aux in ipairs(vuln_auxes) do
      entity:remove_aux_prop(aux)
    end
    vuln_auxes = {}
  end
  local function set_vulnerability(expr)
    if vuln_expr == expr then return end
    vuln_expr = expr
    clear_vuln_auxes()

    -- Break hits (but not ones that also pierce guard, so we don't double-count).
    local break_aux = AuxProp.new()
      :require_hit_element(Element.Break)
      :require_hit_flags_absent(Hit.PierceGuard)
      :require_hit_damage(Compare.GE, BREAK_THRESHOLD)
      :increase_pre_hit_damage(expr)
    -- Anything carrying the PierceGuard flag (covers Break+PierceGuard too).
    local pierce_aux = AuxProp.new()
      :require_hit_flags(Hit.PierceGuard)
      :require_hit_damage(Compare.GE, BREAK_THRESHOLD)
      :increase_pre_hit_damage(expr)

    vuln_auxes = { break_aux, pierce_aux }
    for _, aux in ipairs(vuln_auxes) do
      entity:add_aux_prop(aux)
    end
  end

  -- Immediately strip the bonus (e.g. once fully shattered) so remaining hits of a
  -- multi-hit attack in the same frame don't keep getting boosted.
  local function disable_vulnerability()
    vuln_expr = nil
    clear_vuln_auxes()
  end

  local function is_frozen()
    return entity:remaining_status_time(Hit.Freeze) > 0
  end

  -- Last-known frozen state, refreshed each frame. The Break hit that shatters
  -- stacks is often the same hit that removes Freeze, so by the time the defense
  -- filter runs is_frozen() already reads false. This latch preserves the state
  -- the target had going into the hit.
  local frozen_latch = is_frozen()
  local function was_frozen()
    return frozen_latch or is_frozen()
  end

  -- Current Break-damage bonus fraction from stacks (+ frozen floor), and the
  -- helper that pushes it into the AuxProp. set_vulnerability dedupes, so this is
  -- cheap to call every frame.
  local function current_break_bonus()
    local s = math.max(1, math.min(MAX_STACKS, stacks))
    local t = (MAX_STACKS - s) / (MAX_STACKS - 1)  -- 0 at full stacks, 1 at 1 stack
    local pct = BREAK_BONUS_AT_FULL + t * (BREAK_BONUS_AT_LOW - BREAK_BONUS_AT_FULL)
    if was_frozen() then pct = math.max(pct, FROZEN_BONUS_FLOOR) end
    return pct
  end

  local function update_vulnerability()
    set_vulnerability(string.format("DAMAGE*%.4f", current_break_bonus()))
  end

  -- Spawn an expanding, fading copy of the icon (like Overcharged's pulse).
  local function spawn_burst()
    local node = entity:create_node()
    node:set_texture(TEXTURE)
    node:set_offset(0, -entity:height() - 10)
    node:set_layer(-2)  -- behind the main icon
    node:set_never_flip(true)

    local burst_anim = Animation.new()
    burst_anim:load("shattered.animation")
    burst_anim:set_state("SHATTERED")
    burst_anim:apply(node)
    node:set_color_mode(ColorMode.Multiply)  -- so white(255) tints nothing; alpha still fades

    bursts[#bursts + 1] = { node = node, timer = BURST_FRAMES }
  end

  -- Icon opacity reflects remaining stacks (full at MAX_STACKS, faint near 0).
  -- We ease current_alpha toward target_alpha each frame so it fades gradually.
  local function stack_alpha()
    local frac = stacks / MAX_STACKS
    return 255 * (ICON_MIN_OPACITY + (ICON_MAX_OPACITY - ICON_MIN_OPACITY) * frac)
  end
  local current_alpha = stack_alpha()
  local target_alpha = current_alpha
  local function refresh_icon_alpha()
    target_alpha = stack_alpha()
  end

  local function break_stack(count)
    if stacks <= 0 then return end
    stacks = math.max(0, stacks - count)
    spawn_burst()
    refresh_icon_alpha()

    if stacks <= 0 then
      -- Fully shattered: drop the bonus now, but delay ending the status so the
      -- final burst has time to play before on_delete removes the burst nodes.
      disable_vulnerability()
      if end_timer < 0 then end_timer = BURST_FRAMES end
    else
      -- Re-scale the bonus for the new stack count immediately, not next frame.
      update_vulnerability()
    end
  end

  -- Break vulnerability applies as soon as Shattered lands (scaled by stacks/frozen).
  update_vulnerability()

  local component = entity:create_component(Lifetime.ActiveBattle)
  component.on_update_func = function()
    if guard_timer > 0 then guard_timer = guard_timer - 1 end
    frozen_latch = is_frozen()

    -- Once fully shattered, wait for the final burst to finish, then end the status.
    if end_timer >= 0 then
      end_timer = end_timer - 1
      if end_timer < 0 then status:set_remaining_time(0) end
    end

    -- Break-damage bonus scales with remaining stacks; +50% floor while Frozen.
    update_vulnerability()

    icon:set_scale(base_scale, base_scale)
    top_icon:set_scale(base_scale, base_scale)

    -- Ease the icon opacity toward its target (gradual fade as stacks drop).
    current_alpha = current_alpha + (target_alpha - current_alpha) * 0.15
    local a = math.floor(current_alpha)
    icon:set_color(Color.new(255, 255, 255, a))
    top_icon:set_color(Color.new(255, 255, 255, a))

    -- Grow-and-fade the burst copies, removing them when finished
    for i = #bursts, 1, -1 do
      local b = bursts[i]
      b.timer = b.timer - 1
      local progress = 1 - (b.timer / BURST_FRAMES)  -- 0 -> 1
      local scale = base_scale + (BURST_MAX_SCALE - base_scale) * progress
      b.node:set_scale(scale, scale)
      b.node:set_color(Color.new(255, 255, 255, math.floor(255 * (1 - progress))))
      if b.timer <= 0 then
        entity:sprite():remove_node(b.node)
        table.remove(bursts, i)
      end
    end

    -- Flicker the icon when the status is about to expire
    local remaining = status:remaining_time()
    if remaining and remaining <= 90 and remaining > 0 then
      local vis = math.floor(remaining / 5) % 2 == 0
      icon:set_visible(vis)
      top_icon:set_visible(vis)
    else
      icon:set_visible(true)
      top_icon:set_visible(true)
    end
  end

  -- Shattered reacts to Break-element hits AND anything flagged PierceGuard.
  local function hit_shatters(hit_props)
    return hit_props.element == Element.Break
      or hit_props.secondary_element == Element.Break
      or (hit_props.flags & Hit.PierceGuard) ~= 0
  end

  local function is_qualifying_break(hit_props)
    return hit_shatters(hit_props) and hit_props.damage >= BREAK_THRESHOLD
  end

  local defense_rule = DefenseRule.new(DefensePriority.Last, DefenseOrder.CollisionOnly)

  -- A qualifying Break hit always spends a stack; the count depends on Frozen.
  defense_rule.defense_func = function(defense, attacker, defender, hit_props)
    if guard_timer <= 0 and stacks > 0 and is_qualifying_break(hit_props) then
      break_stack(was_frozen() and FROZEN_STACK_COST or 1)
      guard_timer = 6  -- ~0.1s so one attack's hitbox only eats one stack

      -- Proccing the status refreshes its lifespan (unless that was the last stack).
      if stacks > 0 then
        status:set_remaining_time(status:remaining_time() + PROC_DURATION_GAIN)
      end
    end
  end

  defense_rule.filter_func = function(hit_props)
    -- Re-applying Shattered adds stacks (capped) and refreshes the duration.
    if hit_props.flags & Hit.Shattered ~= 0 then
      stacks = math.min(MAX_STACKS, stacks + REAPPLY_STACK_GAIN)
      refresh_icon_alpha()
      update_vulnerability()
      if INITIAL_DURATION and INITIAL_DURATION > 0 then
        status:set_remaining_time(INITIAL_DURATION)
      end
    end
    return hit_props
  end
  entity:add_defense_rule(defense_rule)

  status.on_delete_func = function()
    component:eject()
    entity:sprite():remove_node(icon)
    entity:sprite():remove_node(top_icon)
    for _, b in ipairs(bursts) do
      entity:sprite():remove_node(b.node)
    end
    bursts = {}
    entity:remove_defense_rule(defense_rule)
    disable_vulnerability()
  end
end
