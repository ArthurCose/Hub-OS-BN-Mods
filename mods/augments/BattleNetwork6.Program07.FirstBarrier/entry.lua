local bn_assets = require("BattleNetwork.Assets")
local BarrierLib = require("dev.GladeWoodsgrove.library.BarriersAndAuras")

local BARRIER_TEXTURE = bn_assets.load_texture("bn6_barriers.png")
local BARRIER_ANIMATION_PATH = bn_assets.fetch_animation_path("bn6_barriers.animation")
local BARRIER_UP_SOUND = bn_assets.load_audio("barrier.ogg")

local function create_barrier(user)
	local barrier = BarrierLib.new_barrier(user, 10)

	-- Barrier/barrier data
	-- Texture & Animiation Path
	barrier:set_texture(BARRIER_TEXTURE)
	barrier:set_animation_path(BARRIER_ANIMATION_PATH)

	-- Animation State that loops while active
	barrier:set_active_state("BARRIER")

	-- Mechnical data
	-- Set element that destroys the defense on hit.
	barrier:set_weakness_element({ Element.Wind })
	
	barrier._defense_rule.on_replace_func = function()
		-- Always call this when defining this function in your mod.
		-- This will perform the expected cleanup for you,
		-- so that you only need to handle your custom behavior,
		-- such as removing additional defense rules, aux props, etc...
		-- This only applies when **replacing** the defense!
		-- That means when Tango replaces your Heal Barrier or Aura70!
		barrier:default_replace_behavior()
	end

	barrier:add_to_owner()
end

---@param augment Augment
function augment_init(augment)
    local player = augment:owner()

    local first_barrier_component = player:create_component(Lifetime.Scene)

    local delay = 1
    first_barrier_component.on_update_func = function(self)
        if delay > 0 then
            delay = delay - 1
        else
		    Resources.play_audio(BARRIER_UP_SOUND)
            create_barrier(player)
            self:eject()
        end
    end
end
