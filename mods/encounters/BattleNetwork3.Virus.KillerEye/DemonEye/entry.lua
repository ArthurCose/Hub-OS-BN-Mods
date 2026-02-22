local shared_character_init = require("../KillerEye/character.lua")

function character_init(character)
    local character_info = {
        name = "DemonEye",
        hp = 150,
        damage = 100,
        palette = Resources.load_texture("palette.png"),
        height = 80,
    }
    shared_character_init(character, character_info)
end
