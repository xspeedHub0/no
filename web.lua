--[[
    Leak Tag by Zleyend | zlhub.net
]]




--[[
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local TEXT = ".gg/ZLHUB\nZLHUB..net"

-- Detección de dispositivo
local isMobile = UserInputService.TouchEnabled
    and not UserInputService.KeyboardEnabled

local TEXT_SIZE = isMobile and 30 or 65

-- Eliminar GUI anterior
local oldGui = player.PlayerGui:FindFirstChild("FootTagGui")
if oldGui then
    oldGui:Destroy()
end

-- Crear GUI
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "FootTagGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 999999
screenGui.Parent = player.PlayerGui

-- Texto elegante
local label = Instance.new("TextLabel")
label.Name = "TextLabel"
label.Size = UDim2.new(0, 300, 0, 80)
label.Position = UDim2.new(0.5, 0, 0.8, 0.5)
label.AnchorPoint = Vector2.new(0.5, 0.5)

label.BackgroundTransparency = 1
label.Text = TEXT
label.Font = Enum.Font.GothamBlack
label.TextSize = TEXT_SIZE
label.TextColor3 = Color3.fromRGB(0,0,0)

-- Sin efectos
label.TextStrokeTransparency = 1
label.TextTransparency = 0

label.ZIndex = 1
label.Parent = screenGui
]]


--// ZL - TEST 05: LIQUID GLASS (PORT DE LOGICA)
--// Adaptacion independiente inspirada en la arquitectura de GlassmorphicUI.
--// No instala ni requiere modulos externos.
--// PixelColorApproximation port: capas GUI, texto, imagenes, raycast transparente,
--// Terrain/agua, sky estimado, footprint filtering y cache por frame.
--// Parametros/fisica trasladados de GlassmorphicUI: refraccion, dispersion,
--// Frost nearest-level siempre activo con el kernel original de EditableImageBlur.
--// superellipse, Fresnel, Glare y Frost. Muestreo PixelColorApproximation integrado.
--// Roblox Luau / Delta Executor

local Players = game:GetService("Players")
local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

--==============================================================
-- CONFIGURACION
--==============================================================

local GRID_W = 20
local GRID_H = 26
local OUTPUT_W = 40
local OUTPUT_H = 40

-- Cuantas celdas se muestrean por frame. Menos = menos picos de lag.
local SAMPLES_PER_FRAME = 700

-- No iniciar una reconstruccion si el ciclo anterior no ha terminado.
local RECON_INTERVAL = 0.30

local GLASS_WIDTH = 220
local GLASS_HEIGHT = 38
local CORNER_RADIUS = 24

-- Parametros trasladados de GlassmorphicUI Config.lua / Attributes.lua.
local SUPER_ELLIPSE_FACTOR = 3
local REFRACTION_FACTOR = 2.10
local CHROMATIC_ABERRATION = 0.20
local THICKNESS_SCALE = 0.15

-- Fresnel (los porcentajes se normalizan como hace Attributes.lua).
local FRESNEL_SIZE_SCALE = 0.10
local FRESNEL_HARDNESS = 40 / 100
local FRESNEL_INTENSITY = 25 / 100

-- Glare.
local GLARE_SIZE_SCALE = 0.2
local GLARE_HARDNESS = 40 / 100
local GLARE_INTENSITY = 70 / 100
local GLARE_CONVERGENCE = 90 / 100
local GLARE_OPPOSITE_SIDE = 50 / 100
local GLARE_ANGLE = math.rad(-50)

-- BlurRadius UDim(0.06, 0); la libreria usa sigma = radius / 3.
local BLUR_RADIUS_SCALE = 0
local FROST_MIX = 0 -- GlassmorphicUI demo no usa mezcla manual de frost
-- Equivalente a Config.DEBUG_FROST_NEAREST_LEVEL = true en la libreria.
-- Siempre usa una sola pasada al nivel de blur discreto mas cercano.
local FROST_NEAREST_LEVEL = true

-- Tinte base ligero (no es un parametro del bloque de valores solicitado).
local TINT = Color3.fromRGB(205, 228, 255)
local TINT_ALPHA = 0 -- Transparency=1 en el demo: sin tinte opaco

-- Constantes de Refraction.lua.
local DISP_CONST = 0.05 * math.sqrt(2) * 1000
local FETCH_ROOM = 0.9

-- Muestreo
local WORLD_DISTANCE = 500
local TEMPORAL_SMOOTHING = 0.6
local GUI_SAMPLE_LIMIT = 8

--==============================================================
-- GUI
--==============================================================

local parent = (gethui and gethui()) or player:WaitForChild("PlayerGui")
local old = parent:FindFirstChild("ZL_TEST05_LiquidGlass")
if old then old:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "ZL_TEST05_LiquidGlass"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = parent

local square = Instance.new("ImageLabel")
square.Name = "GlassPane"
square.AnchorPoint = Vector2.new(0.5, 0.5)
square.Position = UDim2.fromScale(0.5, 0.7)
square.Size = UDim2.fromOffset(GLASS_WIDTH, GLASS_HEIGHT)
square.BackgroundTransparency = 1
square.BorderSizePixel = 0
square.ScaleType = Enum.ScaleType.Stretch
square.ZIndex = 2
square.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, CORNER_RADIUS)
corner.Parent = square

--[[
-- Borde glass independiente del muestreo.
local border = Instance.new("UIStroke")
border.Name = "GlassRim"
border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
border.Color = Color3.fromRGB(232, 245, 255)
border.Thickness = 1.35
border.Transparency = 0.28
border.LineJoinMode = Enum.LineJoinMode.Round
border.Parent = square
]]

local topGlint = Instance.new("Frame")
topGlint.Name = "TopGlint"
topGlint.AnchorPoint = Vector2.new(0.5, 0)
topGlint.Position = UDim2.new(0.5, 0, 0, 2)
topGlint.Size = UDim2.new(0.68, 0, 0, 1)
topGlint.BackgroundColor3 = Color3.new(1, 1, 1)
topGlint.BackgroundTransparency = 1
topGlint.BorderSizePixel = 0
topGlint.ZIndex = 4
topGlint.Parent = square
Instance.new("UICorner", topGlint).CornerRadius = UDim.new(1, 0)


--==============================================================
-- ORIGINAL MEDIA PLAYER WIDGET (220 x 130)
--==============================================================

local WHITE = Color3.fromRGB(255, 255, 255)
local ORANGE = Color3.fromRGB(255, 159, 10)
local PADDING = 10

local function addCorner(parentObject, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = radius
    c.Parent = parentObject
    return c
end

local function makeGlyphButton(parentObject, text, textSize, position)
    local button = Instance.new("TextButton")
    button.AnchorPoint = Vector2.new(0.5, 0.5)
    button.Position = position
    button.Size = UDim2.fromOffset(30, 30)
    button.BackgroundTransparency = 1
    button.Font = Enum.Font.SourceSansBold
    button.TextSize = textSize
    button.TextColor3 = WHITE
    button.Text = text
    button.ZIndex = 6
    button.AutoButtonColor = false
    button.Parent = parentObject
    return button
end

local function makePauseBars(parentObject, height, color)
    local barWidth = math.max(math.round(height * 0.28), 3)
    for i = 1, 2 do
        local bar = Instance.new("Frame")
        bar.AnchorPoint = Vector2.new(0.5, 0.5)
        bar.Position = UDim2.new(
            0.5,
            (if i == 1 then -1 else 1) * barWidth * 0.75,
            0.5,
            0
        )
        bar.Size = UDim2.fromOffset(barWidth, height)
        bar.BackgroundColor3 = color
        bar.BorderSizePixel = 0
        bar.ZIndex = 7
        bar.Parent = parentObject
        addCorner(bar, UDim.new(0.5, 0))
    end
end

--[[
local albumArt = Instance.new("ImageLabel")
albumArt.Name = "AlbumArt"
albumArt.Position = UDim2.fromOffset(PADDING, PADDING)
albumArt.Size = UDim2.fromOffset(44, 44)
albumArt.BackgroundColor3 = Color3.fromRGB(40, 30, 60)
albumArt.BorderSizePixel = 0
albumArt.Image = "rbxassetid://16620841089"
albumArt.ScaleType = Enum.ScaleType.Crop
albumArt.ZIndex = 6
albumArt.Parent = square
addCorner(albumArt, UDim.new(0, 10))
]]
local title = Instance.new("TextLabel")
title.Name = "TrackTitle"
title.Position = UDim2.fromOffset(62, 12)
title.Size = UDim2.new(1, -100, 0, 16)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 15
title.TextColor3 = WHITE
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "ZL HUB"
title.ZIndex = 6
title.Parent = square
--[[
local artist = Instance.new("TextLabel")
artist.Name = "Artist"
artist.Position = UDim2.fromOffset(62, 30)
artist.Size = UDim2.new(1, -100, 0, 14)
artist.BackgroundTransparency = 1
artist.Font = Enum.Font.Gotham
artist.TextSize = 12
artist.TextColor3 = Color3.fromRGB(235, 235, 240)
artist.TextXAlignment = Enum.TextXAlignment.Left
artist.Text = "by boatbomber"
artist.ZIndex = 6
artist.Parent = square
]]
-- Equalizer glyph
local equalizer = Instance.new("Frame")
equalizer.Name = "Equalizer"
equalizer.AnchorPoint = Vector2.new(1, 0)
equalizer.Position = UDim2.new(1, -PADDING, 0, 14)
equalizer.Size = UDim2.fromOffset(14, 13)
equalizer.BackgroundTransparency = 1
equalizer.ZIndex = 6
equalizer.Parent = square

for i, height in {6, 10, 13, 8} do
    local bar = Instance.new("Frame")
    bar.AnchorPoint = Vector2.new(0, 1)
    bar.Position = UDim2.new(0, (i - 1) * 4, 1, 0)
    bar.Size = UDim2.fromOffset(2, height)
    bar.BackgroundColor3 = WHITE
    bar.BorderSizePixel = 0
    bar.ZIndex = 7
    bar.Parent = equalizer
    addCorner(bar, UDim.new(0.5, 0))
end

local elapsedLabel = Instance.new("TextLabel")
elapsedLabel.Name = "Elapsed"
elapsedLabel.Position = UDim2.new(0, PADDING, 1, -48)
elapsedLabel.Size = UDim2.fromOffset(50, 12)
elapsedLabel.BackgroundTransparency = 1
elapsedLabel.Font = Enum.Font.Gotham
elapsedLabel.TextSize = 10
elapsedLabel.TextColor3 = WHITE
elapsedLabel.TextTransparency = 0.2
elapsedLabel.TextXAlignment = Enum.TextXAlignment.Left
elapsedLabel.ZIndex = 6
elapsedLabel.Parent = square

local remainingLabel = Instance.new("TextLabel")
remainingLabel.Name = "Remaining"
remainingLabel.AnchorPoint = Vector2.new(1, 0)
remainingLabel.Position = UDim2.new(1, -PADDING, 1, -48)
remainingLabel.Size = UDim2.fromOffset(50, 12)
remainingLabel.BackgroundTransparency = 1
remainingLabel.Font = Enum.Font.Gotham
remainingLabel.TextSize = 10
remainingLabel.TextColor3 = WHITE
remainingLabel.TextTransparency = 0.2
remainingLabel.TextXAlignment = Enum.TextXAlignment.Right
remainingLabel.ZIndex = 6
remainingLabel.Parent = square

local track = Instance.new("Frame")
track.Name = "ProgressTrack"
track.Position = UDim2.new(0, PADDING, 1, -38)
track.Size = UDim2.new(1, -PADDING * 2, 0, 3)
track.BackgroundColor3 = WHITE
track.BackgroundTransparency = 1
track.BorderSizePixel = 0
track.ZIndex = 6
track.Parent = square
addCorner(track, UDim.new(0.5, 0))

local fill = Instance.new("Frame")
fill.Name = "ProgressFill"
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = WHITE
fill.BackgroundTransparency = 1
fill.BorderSizePixel = 0
fill.ZIndex = 7
fill.Parent = track
addCorner(fill, UDim.new(0.5, 0))


local starButton = makeGlyphButton(
    square, "", 20, UDim2.new(0.11, 0, 1, -19)
)
local previousButton = makeGlyphButton(
    square, "", 16, UDim2.new(0.305, 0, 1, -19)
)
local nextButton = makeGlyphButton(
    square, "", 16, UDim2.new(0.695, 0, 1, -19)
)
local pauseButton = makeGlyphButton(
    square, "", 16, UDim2.new(0.5, 0, 1, -19)
)
-- makePauseBars(pauseButton, 16, WHITE)

-- Picture-in-picture glyph
local pip = Instance.new("Frame")
pip.Name = "PictureInPicture"
pip.AnchorPoint = Vector2.new(0.5, 0.5)
pip.Position = UDim2.new(0.89, 0, 1, -19)
pip.Size = UDim2.fromOffset(20, 15)
pip.BackgroundTransparency = 1
pip.ZIndex = 6
pip.Parent = square

local pipStroke = Instance.new("UIStroke")
pipStroke.Color = WHITE
pipStroke.Thickness = 1.5
pipStroke.Parent = pip
addCorner(pip, UDim.new(0, 5))

local pipInner = Instance.new("Frame")
pipInner.AnchorPoint = Vector2.new(1, 1)
pipInner.Position = UDim2.new(1, -2, 1, -2)
pipInner.Size = UDim2.fromOffset(8, 5)
pipInner.BackgroundColor3 = WHITE
pipInner.BorderSizePixel = 0
pipInner.ZIndex = 7
pipInner.Parent = pip
addCorner(pipInner, UDim.new(0, 2))

local function formatClock(seconds)
    return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local trackLength = 5 * 60 + 9
local elapsed = 12
local playing = true
local starred = false

local function refreshPlayer()
    elapsedLabel.Text = formatClock(elapsed)
    remainingLabel.Text = "" .. formatClock(trackLength - elapsed)
    fill.Size = UDim2.fromScale(elapsed / trackLength, 1)
end

refreshPlayer()

starButton.Activated:Connect(function()
    starred = not starred
    starButton.TextColor3 = if starred then ORANGE else WHITE
end)

previousButton.Activated:Connect(function()
    elapsed = 0
    refreshPlayer()
end)

nextButton.Activated:Connect(function()
    elapsed = (elapsed + 30) % trackLength
    refreshPlayer()
end)

pauseButton.Activated:Connect(function()
    playing = not playing
    pauseButton:SetAttribute("Playing", playing)
end)

-- PiP is a visual control in this demo; toggle its outline emphasis.
pip.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        pipStroke.Transparency = pipStroke.Transparency == 0 and 0.5 or 0
    end
end)

task.spawn(function()
    while gui.Parent do
        task.wait(1)
        if playing then
            elapsed = (elapsed + 1) % trackLength
            refreshPlayer()
        end
    end
end)

--==============================================================
-- EDITABLE IMAGE
--==============================================================

local editable
local createOK, createError = pcall(function()
    editable = AssetService:CreateEditableImage({
        Size = Vector2.new(OUTPUT_W, OUTPUT_H)
    })
    assert(editable, "CreateEditableImage devolvio nil")
    square.ImageContent = Content.fromObject(editable)
end)

if not createOK then
    gui:Destroy()
    warn("[ZL TEST05] EditableImage no disponible: " .. tostring(createError))
    return
end

--==============================================================
-- BUFFERS Y ESTADO
--==============================================================

local PIXEL_COUNT = GRID_W * GRID_H
local OUTPUT_PIXEL_COUNT = OUTPUT_W * OUTPUT_H
local raw = buffer.create(PIXEL_COUNT * 4)
local previous = buffer.create(PIXEL_COUNT * 4)
local output = buffer.create(OUTPUT_PIXEL_COUNT * 4)

local initialized = false
local sampleIndex = 0
local samplesSinceRecon = 0
local lastRecon = 0
local reconBusy = false
local running = true

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = false

local function clamp(x, lo, hi)
    return math.max(lo, math.min(hi, x))
end

local function mix(a, b, t)
    return a + (b - a) * t
end

local function colorLerp(a, b, t)
    return Color3.new(
        mix(a.R, b.R, t),
        mix(a.G, b.G, t),
        mix(a.B, b.B, t)
    )
end

--==============================================================
-- PIXEL COLOR APPROXIMATION: PORT INTEGRADO
--==============================================================

-- La libreria original crea una descripcion de cada GuiObject una vez
-- por frame y luego usa esa descripcion para muestrear muchos puntos.
local guiLayerCache = setmetatable({}, { __mode = "k" })
local samplerFrame = 0
RunService.PostSimulation:Connect(function()
    samplerFrame += 1
end)

local function defaultGuiRecord(object)
    local c = object.BackgroundColor3
    local r, g, b = c.R, c.G, c.B
    local a = 1 - object.BackgroundTransparency

    local gradient = object:FindFirstChildWhichIsA("UIGradient")
    if gradient and #gradient.Color.Keypoints > 0 then
        local cp = gradient.Color.Keypoints[1]
        local tp = gradient.Transparency.Keypoints[1]
        r *= cp.Value.R
        g *= cp.Value.G
        b *= cp.Value.B
        if tp then a *= 1 - tp.Value end
    end

    return { r = r, g = g, b = b, a = a, kind = "default" }
end

local function describeText(object, record)
    local textAlpha = 1 - object.TextTransparency
    record.hasText = textAlpha > 0 and string.find(object.Text, "%S") ~= nil
    if not record.hasText then return record end

    local pos, size = object.AbsolutePosition, object.AbsoluteSize
    local rotation = math.rad(object.Rotation)
    record.posX, record.posY = pos.X, pos.Y
    record.cos, record.sin = math.cos(-rotation), math.sin(-rotation)
    record.sizeX, record.sizeY = size.X, size.Y

    local bounds = object.TextBounds
    record.textBoundsX, record.textBoundsY = bounds.X, bounds.Y
    record.textXAlignment = object.TextXAlignment
    record.textYAlignment = object.TextYAlignment

    local textHeight = math.max(1, object.TextSize)
    local lineCount = math.max(1, math.floor(bounds.Y / textHeight))
    local lineSpacing = 0
    if lineCount > 1 then
        lineSpacing = (bounds.Y - textHeight * lineCount) / (lineCount - 1)
    end
    record.textHeight = textHeight
    record.lineStride = math.max(1, textHeight + lineSpacing)

    local tc = object.TextColor3
    record.textR, record.textG, record.textB = tc.R, tc.G, tc.B
    record.textAlpha = textAlpha
    record.kind = "text"
    return record
end

local function sampleTextRecord(record, x, y)
    local r, g, b, a = record.r, record.g, record.b, record.a
    if not record.hasText then return r, g, b, a end

    local dx, dy = x - record.posX, y - record.posY
    local px = record.cos * dx - record.sin * dy
    local py = record.sin * dx + record.cos * dy
    local sx, sy = record.sizeX, record.sizeY
    local tx, ty = record.textBoundsX, record.textBoundsY

    if record.textXAlignment == Enum.TextXAlignment.Left then
        if px > tx then return r, g, b, a end
    elseif record.textXAlignment == Enum.TextXAlignment.Right then
        if px < sx - tx then return r, g, b, a end
    elseif record.textXAlignment == Enum.TextXAlignment.Center then
        if math.abs(px - sx * 0.5) > tx * 0.5 then return r, g, b, a end
    end

    if record.textYAlignment == Enum.TextYAlignment.Top then
        if py > ty then return r, g, b, a end
    elseif record.textYAlignment == Enum.TextYAlignment.Bottom then
        if py < sy - ty then return r, g, b, a end
    elseif record.textYAlignment == Enum.TextYAlignment.Center then
        if math.abs(py - sy * 0.5) > ty * 0.5 then return r, g, b, a end
    end

    local stride = record.lineStride
    if record.textYAlignment == Enum.TextYAlignment.Top then
        if (py % stride) > record.textHeight then return r, g, b, a end
    elseif record.textYAlignment == Enum.TextYAlignment.Bottom then
        local padding = sy - ty
        if ((py + padding) % stride) > record.textHeight then return r, g, b, a end
    elseif record.textYAlignment == Enum.TextYAlignment.Center then
        local padding = (sy - ty) * 0.5
        if ((py + padding) % stride) > record.textHeight then return r, g, b, a end
    end

    if a > 0 then
        return 0.6 * record.textR + 0.4 * r,
            0.6 * record.textG + 0.4 * g,
            0.6 * record.textB + 0.4 * b,
            record.textAlpha
    end
    return record.textR, record.textG, record.textB, record.textAlpha * 0.6
end

-- Cache de imagen en CPU. Los assets se decodifican asincronicamente,
-- y luego se muestrean desde buffer para evitar llamadas al motor por pixel.
local imageCache = {}
local imageLoading = {}
local editableImageCache = setmetatable({}, { __mode = "k" })
local IMAGE_DOWNSCALE = 0.75
local EDITABLE_IMAGE_REFRESH = 0.75

local function buildMipLevels(pixels, width, height)
    local levels = {{ pixels = pixels, width = width, height = height }}
    while (width > 1 or height > 1) and #levels < 8 do
        local nw, nh = math.max(1, math.floor(width / 2)), math.max(1, math.floor(height / 2))
        local reduced = buffer.create(nw * nh * 4)
        for yy = 0, nh - 1 do
            for xx = 0, nw - 1 do
                local x0, x1 = math.min(xx * 2, width - 1), math.min(xx * 2 + 1, width - 1)
                local y0, y1 = math.min(yy * 2, height - 1), math.min(yy * 2 + 1, height - 1)
                local indexes = {
                    (y0 * width + x0) * 4, (y0 * width + x1) * 4,
                    (y1 * width + x0) * 4, (y1 * width + x1) * 4
                }
                local di = (yy * nw + xx) * 4
                for ch = 0, 3 do
                    local sum = 0
                    for j = 1, 4 do sum += buffer.readu8(pixels, indexes[j] + ch) end
                    buffer.writeu8(reduced, di + ch, math.floor((sum + 2) / 4))
                end
            end
        end
        table.insert(levels, { pixels = reduced, width = nw, height = nh })
        pixels, width, height = reduced, nw, nh
    end
    return levels
end

local function loadImageAsset(uri)
    local id = string.match(uri, "%d+$")
    if not id or imageCache[id] or imageLoading[id] then return end
    imageLoading[id] = true
    task.spawn(function()
        local success, result = pcall(function()
            local full = AssetService:CreateEditableImageAsync(Content.fromUri(uri))
            local fullSize = full.Size
            local smallSize = Vector2.new(
                math.max(1, math.floor(fullSize.X * IMAGE_DOWNSCALE)),
                math.max(1, math.floor(fullSize.Y * IMAGE_DOWNSCALE))
            )
            local small = AssetService:CreateEditableImage({ Size = smallSize })
            small:DrawImageTransformed(Vector2.zero, smallSize / fullSize, 0, full, {
                CombineType = Enum.ImageCombineType.Overwrite,
                PivotPoint = Vector2.zero,
            })
            full:Destroy()
            local pixels = small:ReadPixelsBuffer(Vector2.zero, smallSize)
            small:Destroy()
            return {
                width = smallSize.X,
                height = smallSize.Y,
                levels = buildMipLevels(pixels, smallSize.X, smallSize.Y)
            }
        end)
        if success then imageCache[id] = result end
        imageLoading[id] = nil
    end)
end

local function bilinearImage(level, u, v)
    local w, h = level.width, level.height
    local px = clamp(u * w - 0.5, 0, w - 1)
    local py = clamp(v * h - 0.5, 0, h - 1)
    local x0, y0 = math.floor(px), math.floor(py)
    local x1, y1 = math.min(x0 + 1, w - 1), math.min(y0 + 1, h - 1)
    local fx, fy = px - x0, py - y0
    local i00, i10 = (y0 * w + x0) * 4, (y0 * w + x1) * 4
    local i01, i11 = (y1 * w + x0) * 4, (y1 * w + x1) * 4
    local w11, w10, w01 = fx * fy, fx * (1 - fy), (1 - fx) * fy
    local w00 = (1 - fx) * (1 - fy)
    local rr, gg, bb, aa = 0, 0, 0, 0
    for _, pair in ipairs({{i00,w00},{i10,w10},{i01,w01},{i11,w11}}) do
        local i, weight = pair[1], pair[2]
        rr += buffer.readu8(level.pixels, i) * weight
        gg += buffer.readu8(level.pixels, i + 1) * weight
        bb += buffer.readu8(level.pixels, i + 2) * weight
        aa += buffer.readu8(level.pixels, i + 3) * weight
    end
    return rr / 255, gg / 255, bb / 255, aa / 255
end

local function filteredImage(image, u, v, footprint)
    local levels = image.levels
    local lod = math.max(0, math.log(math.max(1, footprint), 2))
    local lowIndex = math.min(math.floor(lod), #levels - 1)
    local highIndex = math.min(lowIndex + 1, #levels - 1)
    local fraction = clamp(lod - lowIndex, 0, 1)
    local r1,g1,b1,a1 = bilinearImage(levels[lowIndex + 1], u, v)
    if highIndex == lowIndex then return r1,g1,b1,a1 end
    local r2,g2,b2,a2 = bilinearImage(levels[highIndex + 1], u, v)
    return mix(r1,r2,fraction), mix(g1,g2,fraction),
        mix(b1,b2,fraction), mix(a1,a2,fraction)
end

-- Sky fallback, siguiendo el modelo de estimacion dia/noche de la libreria.
local NIGHT_COLOR = Color3.fromRGB(2, 7, 30)
local DAY_COLOR = Color3.fromRGB(89, 178, 210)
local function estimateSky(origin)
    local distFromNoon = math.abs(12 - Lighting.ClockTime) / 12
    local noise = math.noise(origin.X * 70, origin.Y * 70, origin.Z * 70) / 10
    return DAY_COLOR:Lerp(NIGHT_COLOR, clamp(distFromNoon + noise, 0, 1))
end

local function getSkyboxFaceAndCoords(direction)
    local ax, ay, az = math.abs(direction.X), math.abs(direction.Y), math.abs(direction.Z)
    local face, u, v
    if ax > ay and ax > az then
        if direction.X < 0 then
            face = "SkyboxRt"
            u = 1 - (direction.Z / ax + 1) / 2
            v = (direction.Y / ax + 1) / 2
        else
            face = "SkyboxLf"
            u = (direction.Z / ax + 1) / 2
            v = (direction.Y / ax + 1) / 2
        end
    elseif ay > az then
        if direction.Y > 0 then
            face = "SkyboxUp"
            u = 1 - (direction.Z / ay + 1) / 2
            v = (direction.X / ay + 1) / 2
        else
            face = "SkyboxDn"
            u = 1 - (direction.Z / ay + 1) / 2
            v = 1 - (direction.X / ay + 1) / 2
        end
    else
        if direction.Z < 0 then
            face = "SkyboxFt"
            u = (direction.X / az + 1) / 2
            v = (direction.Y / az + 1) / 2
        else
            face = "SkyboxBk"
            u = 1 - (direction.X / az + 1) / 2
            v = (direction.Y / az + 1) / 2
        end
    end
    return face, u, 1 - v
end

local currentSkybox = Lighting:FindFirstChildWhichIsA("Sky")
Lighting.ChildAdded:Connect(function(child)
    if child:IsA("Sky") then currentSkybox = child end
end)
Lighting.ChildRemoved:Connect(function(child)
    if child == currentSkybox then
        currentSkybox = Lighting:FindFirstChildWhichIsA("Sky")
    end
end)

local function sampleSkybox(origin, direction, footprint)
    if currentSkybox then
        local face, u, v = getSkyboxFaceAndCoords(direction.Unit)
        local ok, uri = pcall(function() return currentSkybox[face] end)
        if ok and type(uri) == "string" and uri ~= "" then
            local id = string.match(uri, "%d+$")
            if id then
                if not imageCache[id] then loadImageAsset(uri) end
                local image = imageCache[id]
                if image then
                    local viewport = workspace.CurrentCamera.ViewportSize
                    local texelFootprint = (footprint or 1) * image.height / math.max(1, viewport.Y)
                    local r, g, b = filteredImage(image, u, v, texelFootprint)
                    return Color3.new(r, g, b), 1
                end
            end
        end
    end
    return estimateSky(origin), 1
end

local function describeImage(object, record)
    record.kind = "image"
    record.imageRecord = nil
    record.imageAlpha = 1 - object.ImageTransparency
    if record.imageAlpha <= 0 then return record end

    -- EditableImage objects are snapshotted once per frame, just like the source module.
    local contentOK, sourceType, contentObject = pcall(function()
        return object.ImageContent.SourceType, object.ImageContent.Object
    end)
    if contentOK and sourceType == Enum.ContentSourceType.Object
        and contentObject and contentObject:IsA("EditableImage") then
        local cachedEditable = editableImageCache[contentObject]
        if not cachedEditable or os.clock() - cachedEditable.updatedAt >= EDITABLE_IMAGE_REFRESH then
            local imageSize = contentObject.Size
            local snapshotOK, pixels = pcall(function()
                return contentObject:ReadPixelsBuffer(Vector2.zero, imageSize)
            end)
            if snapshotOK then
                cachedEditable = {
                    width = imageSize.X,
                    height = imageSize.Y,
                    levels = buildMipLevels(pixels, imageSize.X, imageSize.Y),
                    updatedAt = os.clock()
                }
                editableImageCache[contentObject] = cachedEditable
            end
        end
        record.imageRecord = cachedEditable
    else
        local source = object.Image
        local sourceId = string.match(source, "%d+$")
        if sourceId then
            if not imageCache[sourceId] then loadImageAsset(source) end
            record.imageRecord = imageCache[sourceId]
        end
    end

    local pos, size = object.AbsolutePosition, object.AbsoluteSize
    record.posX, record.posY = pos.X, pos.Y
    record.sizeX, record.sizeY = math.max(1, size.X), math.max(1, size.Y)
    local rotation = math.rad(object.Rotation)
    record.cos, record.sin = math.cos(-rotation), math.sin(-rotation)
    record.scaleType = object.ScaleType
    record.rectSize = object.ImageRectSize
    record.rectOffset = object.ImageRectOffset
    local tint = object.ImageColor3
    record.multR, record.multG, record.multB = tint.R, tint.G, tint.B
    return record
end

local function describeGui(object)
    local cached = guiLayerCache[object]
    if cached and cached.frame == samplerFrame then return cached end

    local record = defaultGuiRecord(object)
    local class = object.ClassName
    if class == "TextLabel" or class == "TextButton" or class == "TextBox" then
        record = describeText(object, record)
    elseif class == "ImageLabel" or class == "ImageButton" then
        record = describeImage(object, record)
    end

    record.frame = samplerFrame
    guiLayerCache[object] = record
    return record
end

local function sampleImageRecord(record, x, y, footprint)
    local r,g,b,a = record.r,record.g,record.b,record.a
    local image = record.imageRecord
    if not image then return r,g,b,a end

    local dx, dy = x - record.posX, y - record.posY
    local ox = (record.cos * dx - record.sin * dy) / record.sizeX
    local oy = (record.sin * dx + record.cos * dy) / record.sizeY
    if ox < 0 or ox > 1 or oy < 0 or oy > 1 then return r,g,b,a end

    local u, v = ox, oy
    if record.scaleType == Enum.ScaleType.Fit then
        local imageAspect = image.width / image.height
        local objectAspect = record.sizeX / record.sizeY
        if objectAspect > imageAspect then
            local shown = imageAspect / objectAspect
            local pad = (1 - shown) * 0.5
            if u < pad or u > 1 - pad then return r,g,b,a end
            u = (u - pad) / shown
        else
            local shown = objectAspect / imageAspect
            local pad = (1 - shown) * 0.5
            if v < pad or v > 1 - pad then return r,g,b,a end
            v = (v - pad) / shown
        end
    end

    local rect = record.rectSize
    local off = record.rectOffset
    if rect.X ~= 0 or rect.Y ~= 0 then
        u = clamp(u * rect.X / image.width + off.X / image.width, 0, 1)
        v = clamp(v * rect.Y / image.height + off.Y / image.height, 0, 1)
    end

    local footprintTexels = (footprint or 1) * math.max(
        image.width / record.sizeX,
        image.height / record.sizeY
    )
    local ir,ig,ib,ia = filteredImage(image, u, v, footprintTexels)
    ir *= record.multR; ig *= record.multG; ib *= record.multB
    ia *= record.imageAlpha
    return (1 - ia) * (r * a) + ia * ir,
        (1 - ia) * (g * a) + ia * ig,
        (1 - ia) * (b * a) + ia * ib,
        math.max(ia, a)
end

local function sampleGuiLayer(object, x, y, footprint)
    if not object.Visible then return 0,0,0,0 end
    local record = describeGui(object)
    if record.kind == "text" then
        return sampleTextRecord(record, x, y)
    elseif record.kind == "image" then
        return sampleImageRecord(record, x, y, footprint)
    end
    return record.r, record.g, record.b, record.a
end

local worldRayParams = RaycastParams.new()
worldRayParams.FilterType = Enum.RaycastFilterType.Exclude
worldRayParams.IgnoreWater = false
local worldIgnore = {}

local function sampleWorld(screenX, screenY, footprint)
    camera = workspace.CurrentCamera
    if not camera then return Lighting.Ambient end

    local ray = camera:ScreenPointToRay(screenX, screenY, 0)
    table.clear(worldIgnore)
    if player.Character then worldIgnore[#worldIgnore + 1] = player.Character end
    worldIgnore[#worldIgnore + 1] = gui
    worldRayParams.FilterDescendantsInstances = worldIgnore

    local origin = ray.Origin
    local direction = ray.Direction
    local remaining = WORLD_DISTANCE

    while remaining > 0 do
        local hit = workspace:Raycast(origin, direction * remaining, worldRayParams)
        if not hit then return sampleSkybox(origin, direction, footprint) end

        local instance = hit.Instance
        local fogBlend = 0
        if Lighting.FogEnd > Lighting.FogStart and hit.Distance >= Lighting.FogStart then
            fogBlend = clamp(
                (hit.Distance - Lighting.FogStart) /
                (Lighting.FogEnd - Lighting.FogStart) * 0.9, 0, 0.9
            )
        end

        if instance == workspace.Terrain then
            if hit.Material == Enum.Material.Water then
                return workspace.Terrain.WaterColor:Lerp(Lighting.FogColor, fogBlend),
                    1 - workspace.Terrain.WaterTransparency
            end
            return workspace.Terrain:GetMaterialColor(hit.Material):Lerp(Lighting.FogColor, fogBlend), 1
        end

        local transparency = 1
        if instance:IsA("BasePart") then
            transparency = (1 - instance.Transparency) * (1 - instance.LocalTransparencyModifier)
        end

        if transparency <= 0.05 then
            worldIgnore[#worldIgnore + 1] = instance
            worldRayParams.FilterDescendantsInstances = worldIgnore
            remaining -= hit.Distance
            origin = hit.Position + direction * 0.01
        else
            -- Como en el original, el primer hit visible es suficiente:
            -- no se lanzan raycasts repetidos para componer cristales semitransparentes.
            if instance:IsA("BasePart") then
                return instance.Color:Lerp(Lighting.FogColor, fogBlend), 1 - instance.Transparency
            end
            return Lighting.Ambient, 1
        end
    end

    return sampleSkybox(origin, direction, footprint)
end

-- Equivalente integrado de PixelColorApproximation:GetColorXY.
-- topLayer es opcional; si se especifica, solo se procesan las capas por debajo.
local function getApproxColorXY(x, y, topLayer, footprint)
    local playerGui = player:FindFirstChildOfClass("PlayerGui")
    local guiObjects = playerGui and playerGui:GetGuiObjectsAtPosition(x, y) or {}

    local r,g,b = 0,0,0
    local transmittance = 1
    local topIndex = topLayer and table.find(guiObjects, topLayer) or nil
    local firstIndex = (topIndex or 0) + 1

    for i = firstIndex, #guiObjects do
        local object = guiObjects[i]
        if object ~= square and not object:IsDescendantOf(gui) then
            local cr,cg,cb,ca = sampleGuiLayer(object, x, y, footprint or 1)
            ca = clamp(ca, 0, 1)
            if ca > 0 then
                local weight = transmittance * ca
                r += weight * cr
                g += weight * cg
                b += weight * cb
                transmittance *= 1 - ca
                if transmittance <= 0.001 then break end
            end
        end
    end

    if transmittance > 0 then
        local world, worldAlpha = sampleWorld(x, y, footprint or 1)
        local worldWeight = transmittance * (worldAlpha or 1)
        r += worldWeight * world.R
        g += worldWeight * world.G
        b += worldWeight * world.B
    end

    return Color3.new(clamp(r,0,1), clamp(g,0,1), clamp(b,0,1))
end

--==============================================================
-- SAMPLER: GRID CRUDO SIN REFRACCION
--==============================================================

local function sampleOneCell(index)
    local xIndex = index % GRID_W
    local yIndex = math.floor(index / GRID_W)
    local size = square.AbsoluteSize
    local pos = square.AbsolutePosition

    -- Muestreo plano del fondo, igual que GlassmorphicUI:
    -- la refracción se aplica después, durante la reconstrucción.
    local sx = pos.X + (xIndex + 0.5) * (size.X / GRID_W)
    local sy = pos.Y + (yIndex + 0.5) * (size.Y / GRID_H)

    local viewport = camera and camera.ViewportSize
    if viewport then
        sx = clamp(sx, 0, viewport.X - 1)
        sy = clamp(sy, 0, viewport.Y - 1)
    end

    local footprint = math.max(size.X / GRID_W, size.Y / GRID_H)
    local color = getApproxColorXY(sx, sy, square, footprint)

    local offset = index * 4
    local nr = math.floor(color.R * 255 + 0.5)
    local ng = math.floor(color.G * 255 + 0.5)
    local nb = math.floor(color.B * 255 + 0.5)

    if initialized then
        local pr = buffer.readu8(previous, offset)
        local pg = buffer.readu8(previous, offset + 1)
        local pb = buffer.readu8(previous, offset + 2)
        nr = math.floor(mix(pr, nr, TEMPORAL_SMOOTHING) + 0.5)
        ng = math.floor(mix(pg, ng, TEMPORAL_SMOOTHING) + 0.5)
        nb = math.floor(mix(pb, nb, TEMPORAL_SMOOTHING) + 0.5)
    end

    buffer.writeu8(raw, offset, nr)
    buffer.writeu8(raw, offset + 1, ng)
    buffer.writeu8(raw, offset + 2, nb)
    buffer.writeu8(raw, offset + 3, 255)
end

--==============================================================
-- GLASSMORPHICUI GEOMETRY: SHAPE + REFRACTION + RIM
--==============================================================

local function sdfRoundedRect(qx, qy, radius, exponent, invExponent)
    if qx > 0 and qy > 0 then
        return (qx ^ exponent + qy ^ exponent) ^ invExponent - radius
    end
    local dx = qx - radius
    local dy = qy - radius
    local mx = math.max(dx, 0)
    local my = math.max(dy, 0)
    local inner = math.max(qx, qy) - radius
    return math.sqrt(mx * mx + my * my) + math.min(inner, 0)
end

-- Misma cobertura antialias de Geometry.lua:
-- 0 fuera de la silueta, 255 dentro y rampa de un texel en el borde.
local function shapeCoverage(px, py, winW, winH, stepX, stepY)
    local halfW, halfH = winW * 0.5, winH * 0.5
    local radius = math.min(CORNER_RADIUS, halfW, halfH)
    local qx = math.abs(px - halfW) - (halfW - radius)
    local qy = math.abs(py - halfH) - (halfH - radius)
    local distance = sdfRoundedRect(
        qx,
        qy,
        radius,
        SUPER_ELLIPSE_FACTOR,
        1 / SUPER_ELLIPSE_FACTOR
    )
    local invMaskStep = 1 / math.max(stepX, stepY)
    return math.floor(clamp(0.5 - distance * invMaskStep, 0, 1) * 255 + 0.5)
end

local function edgeFactorAt(depth, thickness, invRefFactor)
    if depth < 0 or depth >= thickness then return 0 end
    local x = 1 - depth / thickness
    local sinI = x * x
    local thetaI = math.asin(clamp(sinI, 0, 1))
    local thetaT = math.asin(clamp(sinI * invRefFactor, 0, 1))
    return math.tan(thetaI - thetaT)
end

local function rimK(size)
    if size <= 0 then return nil end
    return (500 / size) ^ 2 / 1500
end

local function rimFactor(depth, k, hardness)
    if not k then return 0 end
    local b = 1 + hardness - depth * k
    if b <= 0 then return 0 end
    local b2 = b * b
    return math.min(b2 * b2 * b, 1)
end

-- Catmull-Rom reconstruction (la misma familia de interpolacion que Reconstruct.lua).
local function cubicWeights(t)
    local t2, t3 = t * t, t * t * t
    return 0.5 * (2*t2 - t3 - t),
        0.5 * (3*t3 - 5*t2 + 2),
        0.5 * (4*t2 - 3*t3 + t),
        0.5 * (t3 - t2)
end

local function cubicChannel(gx, gy, channel)
    gx = clamp(gx, 0, GRID_W - 1)
    gy = clamp(gy, 0, GRID_H - 1)

    local bx, by = math.floor(gx), math.floor(gy)
    local tx, ty = gx - bx, gy - by
    local wx0, wx1, wx2, wx3 = cubicWeights(tx)
    local wy0, wy1, wy2, wy3 = cubicWeights(ty)

    local x0 = math.max(0, bx - 1)
    local x1 = bx
    local x2 = math.min(GRID_W - 1, bx + 1)
    local x3 = math.min(GRID_W - 1, bx + 2)
    local y0 = math.max(0, by - 1)
    local y1 = by
    local y2 = math.min(GRID_H - 1, by + 1)
    local y3 = math.min(GRID_H - 1, by + 2)

    local function rowFetch(y)
        local base = y * GRID_W
        local a = buffer.readu8(raw, (base + x0) * 4 + channel)
        local b = buffer.readu8(raw, (base + x1) * 4 + channel)
        local c = buffer.readu8(raw, (base + x2) * 4 + channel)
        local d = buffer.readu8(raw, (base + x3) * 4 + channel)
        return a*wx0 + b*wx1 + c*wx2 + d*wx3
    end

    return rowFetch(y0)*wy0 + rowFetch(y1)*wy1
        + rowFetch(y2)*wy2 + rowFetch(y3)*wy3
end

local function calculateGeometry(px, py, winW, winH)
    local halfW, halfH = winW * 0.5, winH * 0.5
    local halfMin = math.min(halfW, halfH)
    local radius = math.min(CORNER_RADIUS, halfW, halfH)
    local insetX, insetY = halfW - radius, halfH - radius
    local exponent = SUPER_ELLIPSE_FACTOR
    local invExponent = 1 / exponent

    local thickness = math.max(1, THICKNESS_SCALE * math.min(winW, winH))
    local invRefFactor = 1 / REFRACTION_FACTOR
    local maxScale = edgeFactorAt(0, thickness, invRefFactor) * DISP_CONST
    local room = FETCH_ROOM * halfMin

    local fresnelSize = FRESNEL_SIZE_SCALE * math.min(winW, winH)
    local glareSize = GLARE_SIZE_SCALE * math.min(winW, winH)
    local fresnelK = rimK(fresnelSize)
    local glareK = rimK(glareSize)

    local absPx, absPy = math.abs(px - halfW), math.abs(py - halfH)
    local sx = (px >= halfW) and 1 or -1
    local sy = (py >= halfH) and 1 or -1

    local function contourAt(d)
        local v = math.min(d / math.max(radius, 0.25 * halfMin), 1)
        local beta = v*v*v * (v * (v*6 - 15) + 10)
        local rho = math.max(0, radius - d + beta * (halfMin - radius))
        local m = 2 + (exponent - 2) * (1 - beta)
        local qx = absPx - (halfW - d - rho)
        local qy = absPy - (halfH - d - rho)
        local g
        if qx > 0 and qy > 0 then
            g = (qx^m + qy^m)^(1/m) - rho
        else
            g = math.max(qx, qy) - rho
        end
        return g, qx, qy, m
    end

    local zeroDepth = thickness
    if glareK then
        zeroDepth = math.max(thickness, (1 + GLARE_HARDNESS) / glareK)
    end

    if contourAt(zeroDepth) < 0 then
        return 0, 0, 0, 0
    end

    local depth = 0
    local g, qx, qy, m = contourAt(0)
    if g < 0 then
        local lo, hi = 0, halfMin
        for _ = 1, 20 do
            local mid = (lo + hi) * 0.5
            if contourAt(mid) < 0 then lo = mid else hi = mid end
        end
        depth = (lo + hi) * 0.5
        g, qx, qy, m = contourAt(depth)
    end

    local dirX, dirY
    if qx > 0 and qy > 0 then
        dirX = sx * qx ^ (m - 1)
        dirY = sy * qy ^ (m - 1)
    elseif qy >= qx then
        dirX, dirY = 0, sy
    else
        dirX, dirY = sx, 0
    end

    local len = math.sqrt(dirX*dirX + dirY*dirY)
    local dispX, dispY, glare = 0, 0, 0
    if len > 1e-9 then
        local nx, ny = dirX / len, dirY / len
        local scale = edgeFactorAt(depth, thickness, invRefFactor) * DISP_CONST
        if maxScale > room then
            local reach = (px - halfW)*nx + (py - halfH)*ny + room
            if maxScale > reach then
                scale = scale * math.max(reach, 0) / maxScale
            end
        end
        dispX, dispY = -nx * scale, -ny * scale

        if glareK then
            local geo = rimFactor(depth, glareK, GLARE_HARDNESS)
            if geo > 0 then
                local angle = math.atan2(-ny, nx)
                if angle < 0 then angle += 2 * math.pi end
                local angleBias = GLARE_ANGLE - math.pi / 4
                local a = (angle + angleBias) * 2
                local farSide = (a > 1.5*math.pi and a < 3.5*math.pi) or a < -0.5*math.pi
                local af = (0.5 + math.sin(a)*0.5) * 1.2
                    * (farSide and GLARE_OPPOSITE_SIDE or 1)
                    * GLARE_INTENSITY
                local glareExponent = 0.1 + GLARE_CONVERGENCE * 2
                glare = clamp(af ^ glareExponent, 0, 1) * geo
            end
        end
    end

    local fresnel = rimFactor(depth, fresnelK, FRESNEL_HARDNESS)
    return dispX, dispY, fresnel, glare
end

--==============================================================
-- EDITABLEIMAGEBLUR KERNEL INTEGRADO (SOURCE ORIGINAL)
--==============================================================
-- Kernel de EditableImageBlur incorporado en linea desde src/Kernel.luau:
-- tres box blurs separables aproximan una gaussiana usando ventanas
-- deslizantes, LUT de normalizacion y acumuladores SWAR. No requiere require.
-- Se usa la ruta sincrona porque el widget es pequeno (150x40); Dispatcher/
-- Actors y WorkerTemplate solo son necesarios para BlurAsync en imagenes grandes.
-- La opcion equivalente a DEBUG_FROST_NEAREST_LEVEL queda siempre activa:
-- se ejecuta una sola llamada al blur con el sigma solicitado.

local FROST_NEAREST_LEVEL = true

--!strict
--!native
--!optimize 2

--[[
	Pure buffer blur kernel. Based on the "3 box blurs approximate a Gaussian"
	technique from https://blog.ivank.net/fastest-gaussian-blur.html

	The pixel buffer is u8 RGBA, row-major: index = ((y * width) + x) * 4 + channel,
	with 0-based x, y, and channel (0 = R .. 3 = A).

	Each box blur is separable (a horizontal pass then a vertical pass) and uses
	a sliding-window accumulator, so per-pixel cost is O(1) regardless of blur
	radius. Passes ping-pong between the caller's buffer and one scratch buffer
	so the window only ever subtracts original pass-input values; this keeps
	the box blur exact, which makes the parallel path's band stitching
	bit-identical to the full-image blur. Six passes (three boxes, horizontal
	then vertical each) means the final result lands back in the caller's
	buffer, so the blur is in place from the caller's point of view.

	The hot passes read and write whole pixels as u32s and slide two SWAR
	accumulators per window: R and B share one accumulator's 16-bit lanes,
	G and A share the other's. A lane holds at most 255 * (2r + 1), so this
	is exact while the box radius stays at or below SWAR_MAX_RADIUS; the rare
	larger radii take a per-channel scalar path with identical math. Window
	sums normalize through a small lookup table (lut[sum] = rounded byte)
	instead of a multiply+round per lane. The horizontal pass unrolls its
	middle loop four pixels at a time; the vertical pass walks four adjacent
	columns per sweep with accumulators in locals, so every 64-byte cache
	line fetched at the column stride yields sixteen useful bytes instead of
	four. Alpha is always blurred with the other lanes (the SWAR passes
	process it at no extra cost); skipAlpha is honored by snapshotting the
	alpha bytes up front and rering them at the end, four pixels per u32.

	This module must stay free of Instance access and globals so that parallel
	workers can require it from any Luau VM.
]]

local BlurKernel = {}

local readu8 = buffer.readu8
local writeu8 = buffer.writeu8
local readu32 = buffer.readu32
local writeu32 = buffer.writeu32
local band = bit32.band
local rshift = bit32.rshift

-- R and B (or G and A) sit 16 bits apart in one accumulator; a lane peaks at
-- 255 * (2 * radius + 1), which fits 16 bits only while radius <= 128.
local SWAR_MAX_RADIUS = 128
local LANE_MASK = 0x00FF00FF

-- Distinct sigmas each get a cache entry, and callers tweening a blur radius
-- can produce thousands of them. Recomputing is cheap, so the cache clears
-- once it reaches a size limit.
local BOX_RADII_CACHE_LIMIT = 512
local boxRadiiCache: { [number]: { number } } = {}
local boxRadiiCacheCount = 0

-- Calculate box radii for a Gaussian blur based on standard deviation and number of boxes
function BlurKernel.boxRadiiForSigma(sigma: number): { number }
	local cached = boxRadiiCache[sigma]
	if cached then
		return cached
	end

	-- Calculate the ideal width of the averaging filter to achieve a Gaussian blur effect.
	local idealFilterWidth = math.sqrt((12 * sigma * sigma / 3) + 1)
	local lowerWidth = math.floor(idealFilterWidth)
	-- Make the width odd to ensure symmetry around the central pixel.
	if lowerWidth % 2 == 0 then
		lowerWidth -= 1
	end
	local upperWidth = (lowerWidth + 1) / 2

	-- Allocate radii to the boxes based on the computed width.
	local boxRadii = {
		(lowerWidth - 1) / 2,
		upperWidth,
		upperWidth,
	}
	if boxRadiiCacheCount >= BOX_RADII_CACHE_LIMIT then
		table.clear(boxRadiiCache)
		boxRadiiCacheCount = 0
	end
	boxRadiiCache[sigma] = boxRadii
	boxRadiiCacheCount += 1
	return boxRadii
end

-- Total reach of the blur in pixels: how far one pixel's value can travel
-- across all three box passes. Band padding must be at least this.
function BlurKernel.supportForSigma(sigma: number): number
	local boxRadii = BlurKernel.boxRadiiForSigma(sigma)
	return boxRadii[1] + boxRadii[2] + boxRadii[3]
end

-- lut[windowSum] = rounded byte, replacing a multiply+round per lane per
-- pixel. 255 * (2r + 1) + 1 entries, so it stays cache-resident for
-- practical radii. The LUT depends only on the radius, and the SWAR passes
-- that consume it only run for integer radii <= SWAR_MAX_RADIUS, so the
-- cache is naturally bounded; two of the three box radii per blur are always
-- equal, making the cache hit even within a single call.
local normalizationLutCache: { [number]: buffer } = {}

local function getNormalizationLut(blurRadius: number): buffer
	local cached = normalizationLutCache[blurRadius]
	if cached then
		return cached
	end

	local inverseArea = 1 / (blurRadius + blurRadius + 1)
	local size = 255 * (blurRadius + blurRadius + 1) + 1
	local lut = buffer.create(size)
	for i = 0, size - 1 do
		writeu8(lut, i, i * inverseArea + 0.5)
	end
	normalizationLutCache[blurRadius] = lut
	return lut
end

-- The radius covers every row pixel, so each pixel becomes the row's average
local function horizontalAverage(source: buffer, target: buffer, imageWidth: number, imageHeight: number)
	local widthTimesFour = imageWidth * 4
	for row = 0, imageHeight - 1 do
		local rowStart = row * widthTimesFour
		local sumR, sumG, sumB, sumA = 0, 0, 0, 0
		for index = rowStart, rowStart + widthTimesFour - 4, 4 do
			local value = readu32(source, index)
			sumR += band(value, 255)
			sumG += band(rshift(value, 8), 255)
			sumB += band(rshift(value, 16), 255)
			sumA += rshift(value, 24)
		end
		local average = (sumR / imageWidth + 0.5) // 1
			+ ((sumG / imageWidth + 0.5) // 1) * 256
			+ ((sumB / imageWidth + 0.5) // 1) * 65536
			+ ((sumA / imageWidth + 0.5) // 1) * 16777216
		for index = rowStart, rowStart + widthTimesFour - 4, 4 do
			writeu32(target, index, average)
		end
	end
end

-- The radius covers every column pixel, so each pixel becomes the column's average
local function verticalAverage(source: buffer, target: buffer, imageWidth: number, imageHeight: number)
	local widthTimesFour = imageWidth * 4
	local columnSpan = (imageHeight - 1) * widthTimesFour
	for column = 0, imageWidth - 1 do
		local columnStart = column * 4
		local sumR, sumG, sumB, sumA = 0, 0, 0, 0
		for index = columnStart, columnStart + columnSpan, widthTimesFour do
			local value = readu32(source, index)
			sumR += band(value, 255)
			sumG += band(rshift(value, 8), 255)
			sumB += band(rshift(value, 16), 255)
			sumA += rshift(value, 24)
		end
		local average = (sumR / imageHeight + 0.5) // 1
			+ ((sumG / imageHeight + 0.5) // 1) * 256
			+ ((sumB / imageHeight + 0.5) // 1) * 65536
			+ ((sumA / imageHeight + 0.5) // 1) * 16777216
		for index = columnStart, columnStart + columnSpan, widthTimesFour do
			writeu32(target, index, average)
		end
	end
end

-- One SWAR box pass over every row: sliding window along x, middle loop
-- unrolled four pixels per iteration.
local function horizontalPass(
	source: buffer,
	target: buffer,
	imageWidth: number,
	imageHeight: number,
	blurRadius: number,
	lut: buffer
)
	local widthTimesFour = imageWidth * 4
	local middleCount = imageWidth - blurRadius - blurRadius - 1
	local unrolled = middleCount // 4
	local remainder = middleCount % 4

	for row = 0, imageHeight - 1 do
		local rowStart = row * widthTimesFour

		local firstValue = readu32(source, rowStart)
		local firstRB = band(firstValue, LANE_MASK)
		local firstGA = band(rshift(firstValue, 8), LANE_MASK)
		local lastValue = readu32(source, rowStart + (imageWidth - 1) * 4)
		local lastRB = band(lastValue, LANE_MASK)
		local lastGA = band(rshift(lastValue, 8), LANE_MASK)

		-- Seed the accumulator with the window that precedes the first pixel
		local accumulatorRB = firstRB * (blurRadius + 1)
		local accumulatorGA = firstGA * (blurRadius + 1)
		for i = 0, blurRadius - 1 do
			local value = readu32(source, rowStart + i * 4)
			accumulatorRB += band(value, LANE_MASK)
			accumulatorGA += band(rshift(value, 8), LANE_MASK)
		end

		local enterIndex = rowStart + blurRadius * 4
		local leaveIndex = rowStart
		local targetIndex = rowStart
		-- Start of the row: the window's trailing side still reads the extended first value
		for _ = 0, blurRadius do
			local value = readu32(source, enterIndex)
			accumulatorRB += band(value, LANE_MASK) - firstRB
			accumulatorGA += band(rshift(value, 8), LANE_MASK) - firstGA
			writeu32(
				target,
				targetIndex,
				readu8(lut, band(accumulatorRB, 0xFFFF))
					+ readu8(lut, band(accumulatorGA, 0xFFFF)) * 256
					+ readu8(lut, rshift(accumulatorRB, 16)) * 65536
					+ readu8(lut, rshift(accumulatorGA, 16)) * 16777216
			)
			enterIndex += 4
			targetIndex += 4
		end
		-- Middle section, four pixels per iteration
		for _ = 1, unrolled do
			local enter1 = readu32(source, enterIndex)
			local enter2 = readu32(source, enterIndex + 4)
			local enter3 = readu32(source, enterIndex + 8)
			local enter4 = readu32(source, enterIndex + 12)
			local leave1 = readu32(source, leaveIndex)
			local leave2 = readu32(source, leaveIndex + 4)
			local leave3 = readu32(source, leaveIndex + 8)
			local leave4 = readu32(source, leaveIndex + 12)
			accumulatorRB += band(enter1, LANE_MASK) - band(leave1, LANE_MASK)
			accumulatorGA += band(rshift(enter1, 8), LANE_MASK) - band(rshift(leave1, 8), LANE_MASK)
			writeu32(
				target,
				targetIndex,
				readu8(lut, band(accumulatorRB, 0xFFFF))
					+ readu8(lut, band(accumulatorGA, 0xFFFF)) * 256
					+ readu8(lut, rshift(accumulatorRB, 16)) * 65536
					+ readu8(lut, rshift(accumulatorGA, 16)) * 16777216
			)
			accumulatorRB += band(enter2, LANE_MASK) - band(leave2, LANE_MASK)
			accumulatorGA += band(rshift(enter2, 8), LANE_MASK) - band(rshift(leave2, 8), LANE_MASK)
			writeu32(
				target,
				targetIndex + 4,
				readu8(lut, band(accumulatorRB, 0xFFFF))
					+ readu8(lut, band(accumulatorGA, 0xFFFF)) * 256
					+ readu8(lut, rshift(accumulatorRB, 16)) * 65536
					+ readu8(lut, rshift(accumulatorGA, 16)) * 16777216
			)
			accumulatorRB += band(enter3, LANE_MASK) - band(leave3, LANE_MASK)
			accumulatorGA += band(rshift(enter3, 8), LANE_MASK) - band(rshift(leave3, 8), LANE_MASK)
			writeu32(
				target,
				targetIndex + 8,
				readu8(lut, band(accumulatorRB, 0xFFFF))
					+ readu8(lut, band(accumulatorGA, 0xFFFF)) * 256
					+ readu8(lut, rshift(accumulatorRB, 16)) * 65536
					+ readu8(lut, rshift(accumulatorGA, 16)) * 16777216
			)
			accumulatorRB += band(enter4, LANE_MASK) - band(leave4, LANE_MASK)
			accumulatorGA += band(rshift(enter4, 8), LANE_MASK) - band(rshift(leave4, 8), LANE_MASK)
			writeu32(
				target,
				targetIndex + 12,
				readu8(lut, band(accumulatorRB, 0xFFFF))
					+ readu8(lut, band(accumulatorGA, 0xFFFF)) * 256
					+ readu8(lut, rshift(accumulatorRB, 16)) * 65536
					+ readu8(lut, rshift(accumulatorGA, 16)) * 16777216
			)
			enterIndex += 16
			leaveIndex += 16
			targetIndex += 16
		end
		for _ = 1, remainder do
			local enterValue = readu32(source, enterIndex)
			local leaveValue = readu32(source, leaveIndex)
			accumulatorRB += band(enterValue, LANE_MASK) - band(leaveValue, LANE_MASK)
			accumulatorGA += band(rshift(enterValue, 8), LANE_MASK) - band(rshift(leaveValue, 8), LANE_MASK)
			writeu32(
				target,
				targetIndex,
				readu8(lut, band(accumulatorRB, 0xFFFF))
					+ readu8(lut, band(accumulatorGA, 0xFFFF)) * 256
					+ readu8(lut, rshift(accumulatorRB, 16)) * 65536
					+ readu8(lut, rshift(accumulatorGA, 16)) * 16777216
			)
			enterIndex += 4
			leaveIndex += 4
			targetIndex += 4
		end
		-- Finish at the end of the row, using the extended last value to fill in
		for _ = imageWidth - blurRadius, imageWidth - 1 do
			local leaveValue = readu32(source, leaveIndex)
			accumulatorRB += lastRB - band(leaveValue, LANE_MASK)
			accumulatorGA += lastGA - band(rshift(leaveValue, 8), LANE_MASK)
			writeu32(
				target,
				targetIndex,
				readu8(lut, band(accumulatorRB, 0xFFFF))
					+ readu8(lut, band(accumulatorGA, 0xFFFF)) * 256
					+ readu8(lut, rshift(accumulatorRB, 16)) * 65536
					+ readu8(lut, rshift(accumulatorGA, 16)) * 16777216
			)
			leaveIndex += 4
			targetIndex += 4
		end
	end
end

-- One SWAR box pass over a single column; used for the width % 4 columns the
-- unrolled vertical pass does not cover.
local function verticalPassColumn(
	source: buffer,
	target: buffer,
	columnStart: number,
	imageHeight: number,
	widthTimesFour: number,
	blurRadius: number,
	lut: buffer
)
	local firstValue = readu32(source, columnStart)
	local firstRB = band(firstValue, LANE_MASK)
	local firstGA = band(rshift(firstValue, 8), LANE_MASK)
	local lastValue = readu32(source, columnStart + (imageHeight - 1) * widthTimesFour)
	local lastRB = band(lastValue, LANE_MASK)
	local lastGA = band(rshift(lastValue, 8), LANE_MASK)

	local accumulatorRB = firstRB * (blurRadius + 1)
	local accumulatorGA = firstGA * (blurRadius + 1)
	for i = 0, blurRadius - 1 do
		local value = readu32(source, columnStart + i * widthTimesFour)
		accumulatorRB += band(value, LANE_MASK)
		accumulatorGA += band(rshift(value, 8), LANE_MASK)
	end

	local enterIndex = columnStart + blurRadius * widthTimesFour
	local leaveIndex = columnStart
	local targetIndex = columnStart
	for _ = 0, blurRadius do
		local value = readu32(source, enterIndex)
		accumulatorRB += band(value, LANE_MASK) - firstRB
		accumulatorGA += band(rshift(value, 8), LANE_MASK) - firstGA
		writeu32(
			target,
			targetIndex,
			readu8(lut, band(accumulatorRB, 0xFFFF))
				+ readu8(lut, band(accumulatorGA, 0xFFFF)) * 256
				+ readu8(lut, rshift(accumulatorRB, 16)) * 65536
				+ readu8(lut, rshift(accumulatorGA, 16)) * 16777216
		)
		enterIndex += widthTimesFour
		targetIndex += widthTimesFour
	end
	for _ = blurRadius + 1, imageHeight - blurRadius - 1 do
		local enterValue = readu32(source, enterIndex)
		local leaveValue = readu32(source, leaveIndex)
		accumulatorRB += band(enterValue, LANE_MASK) - band(leaveValue, LANE_MASK)
		accumulatorGA += band(rshift(enterValue, 8), LANE_MASK) - band(rshift(leaveValue, 8), LANE_MASK)
		writeu32(
			target,
			targetIndex,
			readu8(lut, band(accumulatorRB, 0xFFFF))
				+ readu8(lut, band(accumulatorGA, 0xFFFF)) * 256
				+ readu8(lut, rshift(accumulatorRB, 16)) * 65536
				+ readu8(lut, rshift(accumulatorGA, 16)) * 16777216
		)
		enterIndex += widthTimesFour
		leaveIndex += widthTimesFour
		targetIndex += widthTimesFour
	end
	for _ = imageHeight - blurRadius, imageHeight - 1 do
		local leaveValue = readu32(source, leaveIndex)
		accumulatorRB += lastRB - band(leaveValue, LANE_MASK)
		accumulatorGA += lastGA - band(rshift(leaveValue, 8), LANE_MASK)
		writeu32(
			target,
			targetIndex,
			readu8(lut, band(accumulatorRB, 0xFFFF))
				+ readu8(lut, band(accumulatorGA, 0xFFFF)) * 256
				+ readu8(lut, rshift(accumulatorRB, 16)) * 65536
				+ readu8(lut, rshift(accumulatorGA, 16)) * 16777216
		)
		leaveIndex += widthTimesFour
		targetIndex += widthTimesFour
	end
end

-- One SWAR box pass over every column: four adjacent columns per sweep with
-- their accumulators in locals, so the strided walk uses 16 bytes of every
-- cache line it touches instead of 4.
local function verticalPass(
	source: buffer,
	target: buffer,
	imageWidth: number,
	imageHeight: number,
	blurRadius: number,
	lut: buffer
)
	local widthTimesFour = imageWidth * 4
	local lastBase = (imageHeight - 1) * widthTimesFour
	local groups = imageWidth // 4

	for group = 0, groups - 1 do
		local columnStart = group * 16

		local value1 = readu32(source, columnStart)
		local value2 = readu32(source, columnStart + 4)
		local value3 = readu32(source, columnStart + 8)
		local value4 = readu32(source, columnStart + 12)
		local first1RB, first1GA = band(value1, LANE_MASK), band(rshift(value1, 8), LANE_MASK)
		local first2RB, first2GA = band(value2, LANE_MASK), band(rshift(value2, 8), LANE_MASK)
		local first3RB, first3GA = band(value3, LANE_MASK), band(rshift(value3, 8), LANE_MASK)
		local first4RB, first4GA = band(value4, LANE_MASK), band(rshift(value4, 8), LANE_MASK)

		value1 = readu32(source, lastBase + columnStart)
		value2 = readu32(source, lastBase + columnStart + 4)
		value3 = readu32(source, lastBase + columnStart + 8)
		value4 = readu32(source, lastBase + columnStart + 12)
		local last1RB, last1GA = band(value1, LANE_MASK), band(rshift(value1, 8), LANE_MASK)
		local last2RB, last2GA = band(value2, LANE_MASK), band(rshift(value2, 8), LANE_MASK)
		local last3RB, last3GA = band(value3, LANE_MASK), band(rshift(value3, 8), LANE_MASK)
		local last4RB, last4GA = band(value4, LANE_MASK), band(rshift(value4, 8), LANE_MASK)

		local seed = blurRadius + 1
		local acc1RB, acc1GA = first1RB * seed, first1GA * seed
		local acc2RB, acc2GA = first2RB * seed, first2GA * seed
		local acc3RB, acc3GA = first3RB * seed, first3GA * seed
		local acc4RB, acc4GA = first4RB * seed, first4GA * seed
		for i = 0, blurRadius - 1 do
			local base = i * widthTimesFour + columnStart
			value1 = readu32(source, base)
			value2 = readu32(source, base + 4)
			value3 = readu32(source, base + 8)
			value4 = readu32(source, base + 12)
			acc1RB += band(value1, LANE_MASK)
			acc1GA += band(rshift(value1, 8), LANE_MASK)
			acc2RB += band(value2, LANE_MASK)
			acc2GA += band(rshift(value2, 8), LANE_MASK)
			acc3RB += band(value3, LANE_MASK)
			acc3GA += band(rshift(value3, 8), LANE_MASK)
			acc4RB += band(value4, LANE_MASK)
			acc4GA += band(rshift(value4, 8), LANE_MASK)
		end

		local enterBase = blurRadius * widthTimesFour + columnStart
		local leaveBase = columnStart
		local targetBase = columnStart
		for _ = 0, blurRadius do
			value1 = readu32(source, enterBase)
			value2 = readu32(source, enterBase + 4)
			value3 = readu32(source, enterBase + 8)
			value4 = readu32(source, enterBase + 12)
			acc1RB += band(value1, LANE_MASK) - first1RB
			acc1GA += band(rshift(value1, 8), LANE_MASK) - first1GA
			acc2RB += band(value2, LANE_MASK) - first2RB
			acc2GA += band(rshift(value2, 8), LANE_MASK) - first2GA
			acc3RB += band(value3, LANE_MASK) - first3RB
			acc3GA += band(rshift(value3, 8), LANE_MASK) - first3GA
			acc4RB += band(value4, LANE_MASK) - first4RB
			acc4GA += band(rshift(value4, 8), LANE_MASK) - first4GA
			writeu32(
				target,
				targetBase,
				readu8(lut, band(acc1RB, 0xFFFF))
					+ readu8(lut, band(acc1GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc1RB, 16)) * 65536
					+ readu8(lut, rshift(acc1GA, 16)) * 16777216
			)
			writeu32(
				target,
				targetBase + 4,
				readu8(lut, band(acc2RB, 0xFFFF))
					+ readu8(lut, band(acc2GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc2RB, 16)) * 65536
					+ readu8(lut, rshift(acc2GA, 16)) * 16777216
			)
			writeu32(
				target,
				targetBase + 8,
				readu8(lut, band(acc3RB, 0xFFFF))
					+ readu8(lut, band(acc3GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc3RB, 16)) * 65536
					+ readu8(lut, rshift(acc3GA, 16)) * 16777216
			)
			writeu32(
				target,
				targetBase + 12,
				readu8(lut, band(acc4RB, 0xFFFF))
					+ readu8(lut, band(acc4GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc4RB, 16)) * 65536
					+ readu8(lut, rshift(acc4GA, 16)) * 16777216
			)
			enterBase += widthTimesFour
			targetBase += widthTimesFour
		end
		for _ = blurRadius + 1, imageHeight - blurRadius - 1 do
			value1 = readu32(source, enterBase)
			value2 = readu32(source, enterBase + 4)
			value3 = readu32(source, enterBase + 8)
			value4 = readu32(source, enterBase + 12)
			local leave1 = readu32(source, leaveBase)
			local leave2 = readu32(source, leaveBase + 4)
			local leave3 = readu32(source, leaveBase + 8)
			local leave4 = readu32(source, leaveBase + 12)
			acc1RB += band(value1, LANE_MASK) - band(leave1, LANE_MASK)
			acc1GA += band(rshift(value1, 8), LANE_MASK) - band(rshift(leave1, 8), LANE_MASK)
			acc2RB += band(value2, LANE_MASK) - band(leave2, LANE_MASK)
			acc2GA += band(rshift(value2, 8), LANE_MASK) - band(rshift(leave2, 8), LANE_MASK)
			acc3RB += band(value3, LANE_MASK) - band(leave3, LANE_MASK)
			acc3GA += band(rshift(value3, 8), LANE_MASK) - band(rshift(leave3, 8), LANE_MASK)
			acc4RB += band(value4, LANE_MASK) - band(leave4, LANE_MASK)
			acc4GA += band(rshift(value4, 8), LANE_MASK) - band(rshift(leave4, 8), LANE_MASK)
			writeu32(
				target,
				targetBase,
				readu8(lut, band(acc1RB, 0xFFFF))
					+ readu8(lut, band(acc1GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc1RB, 16)) * 65536
					+ readu8(lut, rshift(acc1GA, 16)) * 16777216
			)
			writeu32(
				target,
				targetBase + 4,
				readu8(lut, band(acc2RB, 0xFFFF))
					+ readu8(lut, band(acc2GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc2RB, 16)) * 65536
					+ readu8(lut, rshift(acc2GA, 16)) * 16777216
			)
			writeu32(
				target,
				targetBase + 8,
				readu8(lut, band(acc3RB, 0xFFFF))
					+ readu8(lut, band(acc3GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc3RB, 16)) * 65536
					+ readu8(lut, rshift(acc3GA, 16)) * 16777216
			)
			writeu32(
				target,
				targetBase + 12,
				readu8(lut, band(acc4RB, 0xFFFF))
					+ readu8(lut, band(acc4GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc4RB, 16)) * 65536
					+ readu8(lut, rshift(acc4GA, 16)) * 16777216
			)
			enterBase += widthTimesFour
			leaveBase += widthTimesFour
			targetBase += widthTimesFour
		end
		for _ = imageHeight - blurRadius, imageHeight - 1 do
			local leave1 = readu32(source, leaveBase)
			local leave2 = readu32(source, leaveBase + 4)
			local leave3 = readu32(source, leaveBase + 8)
			local leave4 = readu32(source, leaveBase + 12)
			acc1RB += last1RB - band(leave1, LANE_MASK)
			acc1GA += last1GA - band(rshift(leave1, 8), LANE_MASK)
			acc2RB += last2RB - band(leave2, LANE_MASK)
			acc2GA += last2GA - band(rshift(leave2, 8), LANE_MASK)
			acc3RB += last3RB - band(leave3, LANE_MASK)
			acc3GA += last3GA - band(rshift(leave3, 8), LANE_MASK)
			acc4RB += last4RB - band(leave4, LANE_MASK)
			acc4GA += last4GA - band(rshift(leave4, 8), LANE_MASK)
			writeu32(
				target,
				targetBase,
				readu8(lut, band(acc1RB, 0xFFFF))
					+ readu8(lut, band(acc1GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc1RB, 16)) * 65536
					+ readu8(lut, rshift(acc1GA, 16)) * 16777216
			)
			writeu32(
				target,
				targetBase + 4,
				readu8(lut, band(acc2RB, 0xFFFF))
					+ readu8(lut, band(acc2GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc2RB, 16)) * 65536
					+ readu8(lut, rshift(acc2GA, 16)) * 16777216
			)
			writeu32(
				target,
				targetBase + 8,
				readu8(lut, band(acc3RB, 0xFFFF))
					+ readu8(lut, band(acc3GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc3RB, 16)) * 65536
					+ readu8(lut, rshift(acc3GA, 16)) * 16777216
			)
			writeu32(
				target,
				targetBase + 12,
				readu8(lut, band(acc4RB, 0xFFFF))
					+ readu8(lut, band(acc4GA, 0xFFFF)) * 256
					+ readu8(lut, rshift(acc4RB, 16)) * 65536
					+ readu8(lut, rshift(acc4GA, 16)) * 16777216
			)
			leaveBase += widthTimesFour
			targetBase += widthTimesFour
		end
	end

	for column = groups * 4, imageWidth - 1 do
		verticalPassColumn(source, target, column * 4, imageHeight, widthTimesFour, blurRadius, lut)
	end
end

--[[
	Per-channel scalar box pass with the same window math, for radii too large
	for the SWAR lanes (radius > SWAR_MAX_RADIUS but under half the
	dimension — enormous sigmas on large images). Rare, so clarity over speed.
]]
local function scalarPass(
	source: buffer,
	target: buffer,
	lineCount: number,
	lineStride: number,
	length: number,
	stride: number,
	blurRadius: number
)
	local inverseArea = 1 / (blurRadius + blurRadius + 1)
	local lastOffset = (length - 1) * stride

	for line = 0, lineCount - 1 do
		local lineStart = line * lineStride
		for colorChannel = 0, 3 do
			local targetIndex = lineStart + colorChannel
			local enterIndex = targetIndex + blurRadius * stride
			local leaveIndex = targetIndex
			local firstValue = readu8(source, targetIndex)
			local lastValue = readu8(source, lineStart + lastOffset + colorChannel)

			local accumulator = firstValue * (blurRadius + 1)
			for i = 0, blurRadius - 1 do
				accumulator += readu8(source, leaveIndex + i * stride)
			end
			for _ = 0, blurRadius do
				accumulator += readu8(source, enterIndex) - firstValue
				writeu8(target, targetIndex, accumulator * inverseArea + 0.5)
				enterIndex += stride
				targetIndex += stride
			end
			for _ = blurRadius + 1, length - blurRadius - 1 do
				accumulator += readu8(source, enterIndex) - readu8(source, leaveIndex)
				writeu8(target, targetIndex, accumulator * inverseArea + 0.5)
				enterIndex += stride
				leaveIndex += stride
				targetIndex += stride
			end
			for _ = length - blurRadius, length - 1 do
				accumulator += lastValue - readu8(source, leaveIndex)
				writeu8(target, targetIndex, accumulator * inverseArea + 0.5)
				leaveIndex += stride
				targetIndex += stride
			end
		end
	end
end

-- Applies the Gaussian-approximating blur to the pixel buffer, in place.
function BlurKernel.blur(
	pixels: buffer,
	imageWidth: number,
	imageHeight: number,
	gaussianRadius: number,
	skipAlpha: boolean?
)
	if imageWidth < 1 or imageHeight < 1 then
		return
	end

	local pixelCount = imageWidth * imageHeight
	local scratch = buffer.create(pixelCount * 4)
	local widthTimesFour = imageWidth * 4
	local halfWidth = imageWidth / 2
	local halfHeight = imageHeight / 2

	-- The SWAR passes blur all four lanes at once (blurring alpha costs
	-- nothing extra), so skipAlpha restores the original alpha bytes
	-- afterward. Snapshot and restore move four alpha bytes per u32.
	local alphaBackup: buffer? = nil
	local alphaGroups = pixelCount // 4
	if skipAlpha then
		local backup = buffer.create(pixelCount)
		for group = 0, alphaGroups - 1 do
			local base = group * 16
			writeu32(
				backup,
				group * 4,
				rshift(readu32(pixels, base), 24)
					+ rshift(readu32(pixels, base + 4), 24) * 256
					+ rshift(readu32(pixels, base + 8), 24) * 65536
					+ rshift(readu32(pixels, base + 12), 24) * 16777216
			)
		end
		for i = alphaGroups * 4, pixelCount - 1 do
			writeu8(backup, i, readu8(pixels, i * 4 + 3))
		end
		alphaBackup = backup
	end

	for _, blurRadius in BlurKernel.boxRadiiForSigma(gaussianRadius) do
		local useSwarHorizontal = blurRadius < halfWidth and blurRadius <= SWAR_MAX_RADIUS
		local useSwarVertical = blurRadius < halfHeight and blurRadius <= SWAR_MAX_RADIUS
		local lut = if useSwarHorizontal or useSwarVertical then getNormalizationLut(blurRadius) else nil

		-- Horizontal: read the caller's buffer, write scratch
		if blurRadius >= halfWidth then
			horizontalAverage(pixels, scratch, imageWidth, imageHeight)
		elseif lut and useSwarHorizontal then
			horizontalPass(pixels, scratch, imageWidth, imageHeight, blurRadius, lut)
		else
			scalarPass(pixels, scratch, imageHeight, widthTimesFour, imageWidth, 4, blurRadius)
		end

		-- Vertical: read scratch, write the caller's buffer
		if blurRadius >= halfHeight then
			verticalAverage(scratch, pixels, imageWidth, imageHeight)
		elseif lut and useSwarVertical then
			verticalPass(scratch, pixels, imageWidth, imageHeight, blurRadius, lut)
		else
			scalarPass(scratch, pixels, imageWidth, 4, imageHeight, widthTimesFour, blurRadius)
		end
	end

	if alphaBackup then
		for group = 0, alphaGroups - 1 do
			local packed = readu32(alphaBackup, group * 4)
			local base = group * 16
			writeu8(pixels, base + 3, band(packed, 255))
			writeu8(pixels, base + 7, band(rshift(packed, 8), 255))
			writeu8(pixels, base + 11, band(rshift(packed, 16), 255))
			writeu8(pixels, base + 15, rshift(packed, 24))
		end
		for i = alphaGroups * 4, pixelCount - 1 do
			writeu8(pixels, i * 4 + 3, readu8(alphaBackup, i))
		end
	end
end




local function frostBlur(source)
    local winSize = square.AbsoluteSize
    local blurRadiusPx = BLUR_RADIUS_SCALE * math.min(winSize.X, winSize.Y)
    local requestedSigma = (blurRadiusPx / 3) * (OUTPUT_W / winSize.X)

    if requestedSigma < 0.0001 then
        buffer.copy(output, 0, source)
        return
    end

    -- Equivalente al branch DEBUG_FROST_NEAREST_LEVEL == true del Frost.lua:
    -- una sola pasada EditableImageBlur.Blur; no mezcla niveles adyacentes.
    if FROST_NEAREST_LEVEL then
        BlurKernel.blur(
            source,
            OUTPUT_W,
            OUTPUT_H,
            requestedSigma,
            true -- skipAlpha: conservar alpha de la silueta
        )
    end

    buffer.copy(output, 0, source)
end

--==============================================================
-- RECONSTRUCTION: DISPERSION + FROST + FRESNEL/GLARE COMPOSITE
--==============================================================

local function reconstruct()
    if reconBusy then return end
    reconBusy = true

    local ok, err = pcall(function()
        local winSize = square.AbsoluteSize
        local winW, winH = winSize.X, winSize.Y
        local stepX, stepY = winW / OUTPUT_W, winH / OUTPUT_H
        local redScale = 1 + CHROMATIC_ABERRATION
        local blueScale = 1 - CHROMATIC_ABERRATION
        local geometryCache = buffer.create(OUTPUT_PIXEL_COUNT * 16)

        -- Stage D: three independent channel fetches when dispersion is enabled.
        for y = 0, OUTPUT_H - 1 do
            local py = (y + 0.5) * stepY
            for x = 0, OUTPUT_W - 1 do
                local px = (x + 0.5) * stepX
                local dx, dy, fresnel, glare = calculateGeometry(px, py, winW, winH)
                local i = (y * OUTPUT_W + x) * 16
                buffer.writef32(geometryCache, i, dx)
                buffer.writef32(geometryCache, i + 4, dy)
                buffer.writef32(geometryCache, i + 8, fresnel)
                buffer.writef32(geometryCache, i + 12, glare)

                local redX = (px + dx * redScale) / winW * GRID_W - 0.5
                local redY = (py + dy * redScale) / winH * GRID_H - 0.5
                local greenX = (px + dx) / winW * GRID_W - 0.5
                local greenY = (py + dy) / winH * GRID_H - 0.5
                local blueX = (px + dx * blueScale) / winW * GRID_W - 0.5
                local blueY = (py + dy * blueScale) / winH * GRID_H - 0.5

                local r = clamp(cubicChannel(redX, redY, 0), 0, 255)
                local g = clamp(cubicChannel(greenX, greenY, 1), 0, 255)
                local b = clamp(cubicChannel(blueX, blueY, 2), 0, 255)

                local outIndex = (y * OUTPUT_W + x) * 4
                r = r * (1 - TINT_ALPHA) + TINT.R * 255 * TINT_ALPHA
                g = g * (1 - TINT_ALPHA) + TINT.G * 255 * TINT_ALPHA
                b = b * (1 - TINT_ALPHA) + TINT.B * 255 * TINT_ALPHA
                buffer.writeu8(output, outIndex, math.floor(r + 0.5))
                buffer.writeu8(output, outIndex + 1, math.floor(g + 0.5))
                buffer.writeu8(output, outIndex + 2, math.floor(b + 0.5))
                buffer.writeu8(
                    output,
                    outIndex + 3,
                    shapeCoverage(px, py, winW, winH, stepX, stepY)
                )
            end
        end

        -- Stage E: Frost blur. The rim is composited after this pass.
        local preFrost = buffer.create(OUTPUT_PIXEL_COUNT * 4)
        buffer.copy(preFrost, 0, output)
        frostBlur(preFrost)

        -- Stage F: original rim compositing: 1 - (1-wf)(1-wg).
        local fresnelScale = FRESNEL_INTENSITY * 0.7
        for y = 0, OUTPUT_H - 1 do
            local py = (y + 0.5) * stepY
            for x = 0, OUTPUT_W - 1 do
                local outIndex = (y * OUTPUT_W + x) * 4
                local geoIndex = (y * OUTPUT_W + x) * 16
                local fresnel = buffer.readf32(geometryCache, geoIndex + 8)
                local glare = buffer.readf32(geometryCache, geoIndex + 12)
                local wf = fresnel * fresnelScale
                local wg = glare
                local white = wf + wg - wf * wg
                if white > 0 then
                    for c = 0, 2 do
                        local value = buffer.readu8(output, outIndex + c)
                        buffer.writeu8(output, outIndex + c,
                            math.floor(value + (255 - value) * white + 0.5))
                    end
                end
            end
        end

        editable:WritePixelsBuffer(
            Vector2.zero,
            Vector2.new(OUTPUT_W, OUTPUT_H),
            output
        )
        buffer.copy(previous, 0, raw)
        initialized = true
    end)

    reconBusy = false
    if not ok then
        warn("[ZL TEST05] Reconstruccion: " .. tostring(err))
    end
end

--==============================================================
-- SCHEDULER: PRESUPUESTO POR FRAME
--==============================================================

local heartbeat
heartbeat = RunService.Heartbeat:Connect(function()
    if not running or not gui.Parent then
        heartbeat:Disconnect()
        return
    end

    -- Muestreo secuencial: una fraccion del grid por frame.
    local processed = 0
    while processed < SAMPLES_PER_FRAME and sampleIndex < PIXEL_COUNT do
        sampleOneCell(sampleIndex)
        sampleIndex += 1
        processed += 1
    end

    if sampleIndex >= PIXEL_COUNT then
        sampleIndex = 0
        samplesSinceRecon += 1

        local now = os.clock()
        if now - lastRecon >= RECON_INTERVAL then
            lastRecon = now
            task.spawn(reconstruct)
        end
    end
end)

--==============================================================
-- DRAG + CIERRE
--==============================================================

local dragging = false
local dragStart
local startPosition
local dragInput

square.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1 then

        dragging = true
        dragStart = input.Position
        startPosition = square.Position

        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

square.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseMovement then
        dragInput = input
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and input == dragInput and dragStart and startPosition then
        local delta = input.Position - dragStart
        square.Position = UDim2.new(
            startPosition.X.Scale,
            startPosition.X.Offset + delta.X,
            startPosition.Y.Scale,
            startPosition.Y.Offset + delta.Y
        )
    end
end)

local lastTap = 0
square.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch then
        local now = os.clock()
        if now - lastTap <= 0.35 then
            running = false
            if heartbeat then heartbeat:Disconnect() end
            if editable then editable:Destroy() end
            gui:Destroy()
        end
        lastTap = now
    end
end)

