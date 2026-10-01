local FRAME1 = { 1, 6 }
local FRAMES = { FRAME1 }

function card_init(user)
	local action = Action.new(user, "CHARACTER_IDLE")
	action:override_animation_frames(FRAMES)
	action:set_lockout(ActionLockout.new_animation())
	action.on_execute_func = function(self, user)
		self:on_anim_frame(1, function()
			local attack_ids = {
				"BattleNetwork2.Class01.Standard.137.Candle1",
				"BattleNetwork3.Class01.Standard.124.Pawn",
				"BattleNetwork6.Class01.Standard.134.Wind",
				"BattleNetwork6.Class01.Standard.135.Fan",
				"BattleNetwork6.Class01.Standard.149",
				"BattleNetwork6.Class01.Standard.150",
				"BattleNetwork6.Class01.Standard.151",
				"BattleNetwork6.Class01.Standard.152",
				"BattleNetwork6.Class01.Standard.154.Guardian",
				"dev.delta.card.xylos",
				"Purin.Card.Class10.Standard.024",
				"MysticalSobble.card.mega.10.Outrage"
			}
			local chosen = attack_ids[math.random(#attack_ids)]
			user:set_counterable(false)
			if chosen then
				local obj = CardProperties.from_package(chosen)
				obj.prevent_time_freeze_counter = true
				obj.skip_time_freeze_intro = true
				user:queue_action(Action.from_card(user, obj))
			end
		end)
	end

	return action
end
