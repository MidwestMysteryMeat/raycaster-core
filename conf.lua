--[[
    LÖVE configuration — raycaster + worldgen core
]]

function love.conf(t)
    t.identity = "raycaster_core"
    t.version  = "11.4"

    t.window.title     = "Raycaster + Worldgen"
    t.window.width     = 1024
    t.window.height    = 640
    t.window.resizable = true
    t.window.minwidth  = 640
    t.window.minheight = 480
    t.window.vsync     = 0   -- off so the FPS readout shows true render cost

    -- Unused modules. The renderer is pure love.graphics work on a canvas;
    -- there is no audio, no physics and no video in this library.
    t.modules.joystick = false
    t.modules.physics  = false
    t.modules.video    = false
    t.modules.audio    = false
    t.modules.sound    = false
end
