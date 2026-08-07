function card_init(user, props)
    local action = Action.new(user, "CHARACTER_IDLE");
    local frames = { { 1, 30 } }

    action:override_animation_frames(frames);

    action.on_execute_func = function(self)
        user:apply_status(Hit.StoneBody, 1800)
    end

    return action;
end
