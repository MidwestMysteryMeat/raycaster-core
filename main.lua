--[[
    Raycaster + Procedural Generation — demo harness

    This is not a game and not part of the library — delete it once you have
    what you need. It is the smallest program that exercises the two systems
    this repo exists to provide:

      * raycaster.lua  — DDA software raycaster (walls, sky/floor, ceilings,
                         doors, stairs, corruption tint, atmospheric fog)
      * worldgen.lua   — BSP dungeon generator (rooms, corridors, doors,
                         stairs, multi-floor, seeded)

    Everything here is scaffolding: generate a world, walk around it, and
    print enough state on screen to tell whether the renderer and the
    generator are behaving.

    Run:  love .              or  lovec .   (console build, prints boot log)
          love . --selftest   generate every biome, render each, screenshot, exit
]]

local Raycaster  = require("raycaster")
local WorldGen   = require("worldgen")
local Player     = require("player")
local Camera     = require("camera")
local Doors      = require("doors")
local Themes     = require("themes")
local Corruption = require("corruption")
local Atmosphere = require("atmosphere")

-- =============================================================================
-- Configuration
-- =============================================================================

-- renderWidth/renderHeight are the only fields the raycaster reads. The world
-- is drawn to a canvas at that resolution and then scaled to the window, which
-- gives the chunky software-renderer look and keeps the cost of the per-column
-- ray loop fixed regardless of how large the window is.
local CONFIG = {
    screenWidth  = 1024,
    screenHeight = 640,
    renderWidth  = 640,
    renderHeight = 400,
    showMinimap  = true,
    showFPS      = true,
    showHelp     = true,
}

-- Biomes cycled by [B], in display order. These are keys into WorldGen.BIOMES;
-- each carries its own room sizing, corridor width, wall palette and ceiling
-- flag. See docs/WORLDGEN.md for the table.
local BIOME_ORDER = {
    "dungeon", "cave", "crypt", "mine", "town", "desert_ruins", "forest",
    "void_sanctum", "castle", "coral_reef", "kelp_forest", "volcanic_vent",
    "abyssal_trench", "sunken_ruins",
}

local GEN_OPTIONS = {
    width  = 48,
    height = 48,
    floors = 3,
}

-- =============================================================================
-- State
-- =============================================================================

local player, map, canvas
local biomeIndex    = 1
local currentSeed   = 0
local themeOverride = nil   -- set by [T]; nil means use the biome's own theme
local litAtmosphere = true  -- [G]: true = "safe" preset variant, false = "hostile"
local genTimeMs     = 0
local stairCooldown = 0
local statusText, statusTimer = nil, 0

local fps = { frames = 0, time = 0, current = 0 }

-- =============================================================================
-- World setup
-- =============================================================================

local function setStatus(text, duration)
    statusText  = text
    statusTimer = duration or 2.0
end

-- Register the current floor's doors with the Doors module.
-- WorldGen.generate() does this for floor 1 only, so it has to be repeated on
-- every floor change or the new floor's doors are invisible to the raycaster
-- and non-solid to collision.
local function syncDoorsForCurrentFloor()
    Doors.init()
    local floorData = map:getData()
    if floorData and floorData.doors then
        for _, door in ipairs(floorData.doors) do
            Doors.add(door.x, door.y, door.dir)
        end
    end
end

-- Ceiling zones tell the raycaster which tiles get a dark ceiling instead of
-- open sky. Indoor biomes cover the whole grid; outdoor biomes get none, so the
-- sky gradient shows above the walls.
local function applyCeilingZones()
    Raycaster.clearCeilingZones()

    local biome = map.biome or {}
    if not biome.hasCeiling then return end

    local floorData = map:getData()
    if floorData.data then
        Raycaster.addCeilingZone(1, 1, #floorData.data[1], #floorData.data)
    end
end

--- Generate a world and point the renderer at it.
-- @param biomeId string  key into WorldGen.BIOMES
-- @param seed    number  generation seed; the same seed rebuilds the same dungeon
local function generateWorld(biomeId, seed)
    local t0 = love.timer.getTime()

    currentSeed = seed
    map = WorldGen.generate(biomeId, {
        width  = GEN_OPTIONS.width,
        height = GEN_OPTIONS.height,
        floors = GEN_OPTIONS.floors,
        seed   = seed,
    })

    genTimeMs = (love.timer.getTime() - t0) * 1000

    player = Player.create(map.spawnX, map.spawnY)

    local theme = themeOverride or map.theme or "dungeon"
    Raycaster.init(CONFIG, map, theme)
    applyCeilingZones()

    -- Themes and Atmosphere share a key set, so the biome's theme name doubles
    -- as the atmosphere preset (fog density/colour, ambient light, view
    -- distance, vignette, colour grading).
    -- Every preset has a "hostile" (unlit, heavy fog, strong vignette) and a
    -- "safe" (lit, long view distance) variant, blended by baseEstablished.
    -- The demo defaults to lit: several hostile presets sit at ambient 0.15,
    -- which is a deliberate look in a survival game but hides the renderer.
    -- [G] toggles between them.
    local preset = Atmosphere.hasPreset(theme) and theme or "dungeon"
    Atmosphere.init(preset)
    Atmosphere.setEnvironment(preset)
    Atmosphere.setBaseEstablished(litAtmosphere)
    Atmosphere.snapToPreset()   -- skip the transition blend, show the preset now

    Corruption.clear()
    Camera.init()
    stairCooldown = 0
end

local function regenerate()
    generateWorld(BIOME_ORDER[biomeIndex], math.floor(os.time() + love.timer.getTime() * 1000))
end

-- =============================================================================
-- Self test (love . --selftest)
-- =============================================================================

-- Walks every biome at a fixed seed, one per frame: generate it, assert the
-- generator produced a usable map, let love.draw render it, and capture the
-- frame to shots/<biome>.png. Exits non-zero if any biome failed. This is the
-- only automated coverage in this repo — and the shots double as the
-- reference images in docs/WORLDGEN.md.
-- After the biomes, a second phase fires every key binding once and checks the
-- handler does not error. Cheap, and it earns its keep: it is what caught the
-- [T] handler treating Themes.getList() records as plain strings.
local SELFTEST_SEED = 12345
local SELFTEST_KEYS = { "e", "b", "p", "t", "t", "y", "g", "g", "v", "v", "x", "c", "m", "m", "f", "h" }

local selfTest = { active = false, phase = "biomes", index = 0, keyIndex = 0, failures = {} }

local function finishSelfTest()
    selfTest.active = false

    if #selfTest.failures > 0 then
        print("SELFTEST FAILED (" .. #selfTest.failures .. ")")
        for _, f in ipairs(selfTest.failures) do print("  " .. f) end
        love.event.quit(1)
    else
        print("shots: " .. love.filesystem.getSaveDirectory() .. "/shots")
        print("SELFTEST PASSED — " .. #BIOME_ORDER .. " biomes generated and rendered, "
            .. #SELFTEST_KEYS .. " key bindings exercised")
        love.event.quit(0)
    end
end

-- Fires one binding per frame. love.keypressed is defined further down; look it
-- up through _G at call time rather than capturing it here.
local function runSelfTestKeyStep()
    selfTest.keyIndex = selfTest.keyIndex + 1

    local key = SELFTEST_KEYS[selfTest.keyIndex]
    if not key then
        finishSelfTest()
        return
    end

    local ok, err = pcall(love.keypressed, key)
    if ok then
        print(string.format("  ok   key [%s]", key))
    else
        table.insert(selfTest.failures, "key " .. key .. ": " .. tostring(err))
        print("  FAIL key [" .. key .. "]: " .. tostring(err))
    end
end

local function runSelfTestStep()
    if selfTest.phase == "keys" then
        runSelfTestKeyStep()
        return
    end

    selfTest.index = selfTest.index + 1

    local biomeId = BIOME_ORDER[selfTest.index]
    if not biomeId then
        print("selftest: exercising " .. #SELFTEST_KEYS .. " key bindings")
        selfTest.phase = "keys"
        return
    end

    -- Keep biomeIndex in step so the on-screen debug panel (and therefore the
    -- captured shot) names the biome actually being rendered.
    biomeIndex = selfTest.index

    local ok, err = pcall(function()
        generateWorld(biomeId, SELFTEST_SEED)

        local floorData = map:getData()
        assert(floorData.data, "no grid data")
        assert(floorData.rooms and #floorData.rooms > 0, "no rooms carved")
        assert(map:isWalkable(player.x, player.y), "spawn point is not walkable")
        assert(map:getFloorCount() == GEN_OPTIONS.floors, "wrong floor count")

        -- Prove the ray loop survives this map before letting love.draw run it.
        love.graphics.setCanvas(canvas)
        love.graphics.clear()
        local zBuffer = Raycaster.render(Camera.update(player, 1 / 60, map), CONFIG)
        love.graphics.setCanvas()
        assert(zBuffer and #zBuffer > 0, "empty z-buffer")
    end)

    if ok then
        print(string.format("  ok   %-16s %2d rooms  %5.1f ms",
            biomeId, #map:getData().rooms, genTimeMs))
        -- Queued now, resolved at the end of this frame's draw — which renders
        -- the world just generated above.
        love.graphics.captureScreenshot("shots/" .. biomeId .. ".png")
    else
        table.insert(selfTest.failures, biomeId .. ": " .. tostring(err))
        print("  FAIL " .. biomeId .. ": " .. tostring(err))
    end
end

-- =============================================================================
-- Debug overlays
-- =============================================================================

-- Top-down view of the current floor: walls, doors, stairs, player.
local function drawMinimap()
    local floorData = map:getData()
    local grid = floorData.data
    if not grid then return end

    local size    = 3
    local originX = 10
    local originY = 10
    local h       = #grid
    local w       = #grid[1]

    love.graphics.setColor(0, 0, 0, 0.6)
    love.graphics.rectangle("fill", originX - 2, originY - 2, w * size + 4, h * size + 4)

    for y = 1, h do
        for x = 1, w do
            local tile = grid[y][x]
            if tile == 0 then
                love.graphics.setColor(0.25, 0.25, 0.30, 0.9)   -- open floor
            elseif tile == 10 then
                love.graphics.setColor(0.80, 0.55, 0.20, 0.9)   -- door
            elseif tile == 11 then
                love.graphics.setColor(0.30, 0.90, 0.40, 0.9)   -- stairs up
            elseif tile == 12 then
                love.graphics.setColor(0.90, 0.40, 0.40, 0.9)   -- stairs down
            else
                love.graphics.setColor(0.08, 0.08, 0.10, 0.9)   -- wall
            end
            love.graphics.rectangle("fill", originX + (x - 1) * size, originY + (y - 1) * size, size, size)
        end
    end

    local px = originX + (player.x - 1) * size
    local py = originY + (player.y - 1) * size
    love.graphics.setColor(1, 1, 0.2)
    love.graphics.circle("fill", px, py, 2.5)
    love.graphics.line(px, py, px + player.dirX * size * 3, py + player.dirY * size * 3)
end

local function drawDebugPanel(windowW, windowH)
    local floorData = map:getData()
    local roomCount = floorData.rooms and #floorData.rooms or 0

    local lines = {
        string.format("biome    %s", BIOME_ORDER[biomeIndex]),
        string.format("theme    %s%s", themeOverride or map.theme, themeOverride and "  [override]" or ""),
        string.format("floor    %d/%d  %s", map.currentFloor, map:getFloorCount(), map:getFloorName()),
        string.format("seed     %d", currentSeed),
        string.format("gen      %.1f ms   %d rooms", genTimeMs, roomCount),
        string.format("grid     %dx%d", GEN_OPTIONS.width, GEN_OPTIONS.height),
        string.format("pos      %.2f, %.2f", player.x, player.y),
        string.format("render   %dx%d", CONFIG.renderWidth, CONFIG.renderHeight),
        string.format("atmos    %s", litAtmosphere and "safe (lit)" or "hostile (dark)"),
        string.format("corrupt  %d sources", Corruption.getSourceCount()),
    }
    if CONFIG.showFPS then
        table.insert(lines, string.format("fps      %d", fps.current))
    end

    local panelW = 220
    local panelH = #lines * 14 + 10
    local x = windowW - panelW - 10

    love.graphics.setColor(0, 0, 0, 0.6)
    love.graphics.rectangle("fill", x, 10, panelW, panelH)
    love.graphics.setColor(0.7, 0.9, 1.0)
    for i, line in ipairs(lines) do
        love.graphics.print(line, x + 6, 15 + (i - 1) * 14)
    end

    if statusText then
        love.graphics.setColor(1, 1, 1, math.min(1, statusTimer))
        love.graphics.printf(statusText, 0, windowH * 0.75, windowW, "center")
    end

    if CONFIG.showHelp then
        love.graphics.setColor(1, 1, 1, 0.5)
        love.graphics.print(
            "WASD move | mouse look | E door | B biome | P reseed | T theme | Y biome theme | " ..
            "G light | V camera | X/C corruption | M map | F fps | H help | F5 shot | ESC quit",
            10, windowH - 18)
    end
end

local function drawCrosshair(windowW, windowH)
    local cx, cy = windowW / 2, windowH / 2
    love.graphics.setColor(1, 1, 1, 0.4)
    love.graphics.line(cx - 5, cy, cx + 5, cy)
    love.graphics.line(cx, cy - 5, cx, cy + 5)
end

-- =============================================================================
-- LÖVE callbacks
-- =============================================================================

function love.load(args)
    for _, a in ipairs(args or {}) do
        if a == "--selftest" then selfTest.active = true end
    end

    love.window.setMode(CONFIG.screenWidth, CONFIG.screenHeight, {
        resizable = true,
        minwidth  = 640,
        minheight = 480,
        vsync     = 0,
    })
    love.window.setTitle("Raycaster + Worldgen")

    canvas = love.graphics.newCanvas(CONFIG.renderWidth, CONFIG.renderHeight)
    canvas:setFilter("nearest", "nearest")

    Corruption.init()
    Camera.init()

    if selfTest.active then
        love.filesystem.createDirectory("shots")
        print("selftest: generating " .. #BIOME_ORDER .. " biomes at seed " .. SELFTEST_SEED)
        generateWorld(BIOME_ORDER[1], SELFTEST_SEED)
        return
    end

    love.mouse.setRelativeMode(true)
    regenerate()

    print("Raycaster + Worldgen demo")
    print("WASD move, mouse look, E doors, B biome, P reseed, T theme, V camera, X corruption")
end

function love.update(dt)
    if selfTest.active then
        runSelfTestStep()
        return
    end

    Player.update(player, dt, map)
    Camera.update(player, dt, map)
    Doors.update(dt)
    Corruption.update(dt, map)
    Atmosphere.update(dt)

    -- Stairs: standing on an up/down staircase tile changes floor.
    if stairCooldown > 0 then
        stairCooldown = stairCooldown - dt
    else
        local stair = map:getStairsAt(player.x, player.y)
        if stair and stair.targetFloor and stair.targetX then
            local newX, newY = map:changeFloor(stair.targetFloor, stair.targetX, stair.targetY)
            if newX and newY then
                player.x, player.y = newX, newY
                syncDoorsForCurrentFloor()
                applyCeilingZones()
                stairCooldown = 1.5
                setStatus(map:getFloorName())
            end
        end
    end

    if statusTimer > 0 then
        statusTimer = statusTimer - dt
        if statusTimer <= 0 then statusText = nil end
    end

    fps.frames = fps.frames + 1
    fps.time   = fps.time + dt
    if fps.time >= 0.5 then
        fps.current = math.floor(fps.frames / fps.time + 0.5)
        fps.frames, fps.time = 0, 0
    end
end

function love.draw()
    -- The self test deliberately draws too: each frame renders the biome that
    -- frame's update generated, and the queued screenshot captures it.

    -- 1. Raycast the world into the low-resolution canvas.
    love.graphics.setCanvas(canvas)
    love.graphics.clear()
    love.graphics.setColor(1, 1, 1)
    Raycaster.render(Camera.getState(), CONFIG)
    love.graphics.setCanvas()

    -- 2. Scale that canvas to fill the window, letterboxed, nearest-neighbour.
    local windowW, windowH = love.graphics.getDimensions()
    local scale   = math.min(windowW / CONFIG.renderWidth, windowH / CONFIG.renderHeight)
    local offsetX = (windowW - CONFIG.renderWidth * scale) / 2
    local offsetY = (windowH - CONFIG.renderHeight * scale) / 2

    love.graphics.setColor(1, 1, 1)
    love.graphics.draw(canvas, offsetX, offsetY, 0, scale, scale)

    -- 3. Atmosphere overlays at full window resolution, on top of the scaled image.
    Atmosphere.drawVignette(windowW, windowH)
    Atmosphere.drawDisturbance(windowW, windowH)

    if CONFIG.showMinimap then drawMinimap() end
    drawDebugPanel(windowW, windowH)
    drawCrosshair(windowW, windowH)
end

function love.keypressed(key)
    -- Ignore real keyboard input while the self test runs, except the synthetic
    -- presses the key phase drives through here itself.
    if selfTest.active and selfTest.phase ~= "keys" then return end

    if key == "escape" then
        love.event.quit()

    elseif key == "e" then
        local opened = Doors.interact(player.x, player.y, player.dirX, player.dirY)
        setStatus(opened and "door" or "nothing to open", 1.0)

    elseif key == "b" then
        biomeIndex = biomeIndex % #BIOME_ORDER + 1
        regenerate()
        setStatus("biome: " .. BIOME_ORDER[biomeIndex])

    elseif key == "p" then
        regenerate()
        setStatus("reseeded: " .. currentSeed)

    elseif key == "t" then
        -- Cycle the visual theme independently of the biome: same geometry,
        -- different palette, fog and atmosphere. Re-uses the current seed so
        -- only the look changes.
        -- Themes.getList() returns {id = ..., name = ...} records, not strings.
        local list = Themes.getList()
        local current = themeOverride or map.theme
        local nextIndex = 1
        for i, entry in ipairs(list) do
            if entry.id == current then
                nextIndex = i % #list + 1
                break
            end
        end
        themeOverride = list[nextIndex].id
        generateWorld(BIOME_ORDER[biomeIndex], currentSeed)
        setStatus("theme: " .. themeOverride)

    elseif key == "y" then
        themeOverride = nil
        generateWorld(BIOME_ORDER[biomeIndex], currentSeed)
        setStatus("theme: biome default")

    elseif key == "g" then
        litAtmosphere = not litAtmosphere
        Atmosphere.setBaseEstablished(litAtmosphere)
        setStatus("atmosphere: " .. (litAtmosphere and "safe (lit)" or "hostile (dark)"))

    elseif key == "v" then
        setStatus(Camera.toggle() and "third person" or "first person", 1.0)

    elseif key == "x" then
        -- Drop a corruption source at the player's feet. It spreads over time
        -- and the raycaster tints nearby walls and floors.
        local tx, ty = math.floor(player.x), math.floor(player.y)
        Corruption.addSource(tx, ty, 1.0)
        setStatus("corruption source at " .. tx .. "," .. ty)

    elseif key == "c" then
        Corruption.clear()
        setStatus("corruption cleared")

    elseif key == "m" then
        CONFIG.showMinimap = not CONFIG.showMinimap
    elseif key == "f" then
        CONFIG.showFPS = not CONFIG.showFPS
    elseif key == "h" then
        CONFIG.showHelp = not CONFIG.showHelp

    elseif key == "f5" then
        love.graphics.captureScreenshot(os.time() .. ".png")
        setStatus("screenshot -> " .. love.filesystem.getSaveDirectory())
    end
end

function love.mousemoved(_, _, dx, dy)
    if selfTest.active then return end
    Player.mouseLook(player, dx, dy)
end

function love.wheelmoved(_, dy)
    Camera.zoom(dy)
end
