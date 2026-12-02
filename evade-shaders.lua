--[[
    EVADE SHADERS v2
    Client-side color grading & post FX for Evade.
    Does not touch gameplay, characters, or anti-cheat.

    Executor:  loadstring(game:HttpGet("RAW_URL"))()
    Toggle UI: RightShift

    The window is 640 x 400 landscape and auto-scales to the viewport,
    so it reads the same on phone and PC.
]]

local Lighting     = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local UIS          = game:GetService("UserInputService")
local Players      = game:GetService("Players")

-- ============================================================
-- palette
-- ============================================================
local C = {
    bg     = Color3.fromRGB(20, 20, 23),
    panel  = Color3.fromRGB(17, 17, 20),
    card   = Color3.fromRGB(26, 26, 31),
    raise  = Color3.fromRGB(32, 32, 39),
    line   = Color3.fromRGB(41, 41, 48),
    t1     = Color3.fromRGB(233, 233, 236),
    t2     = Color3.fromRGB(154, 154, 163),
    t3     = Color3.fromRGB(107, 107, 117),
    accent = Color3.fromRGB(224, 122, 63),
    track  = Color3.fromRGB(43, 43, 51),
    fill   = Color3.fromRGB(90, 90, 101),
}

local DESIGN_W, DESIGN_H = 640, 400
local SIDE_W = 88
local SL_H, TG_H, SEC_H = 23, 22, 16

-- ============================================================
-- helpers
-- ============================================================
local function new(class, props, parent)
    local o = Instance.new(class)
    if props then
        for k, v in pairs(props) do
            o[k] = v
        end
    end
    if parent then
        o.Parent = parent
    end
    return o
end

local function corner(obj, r)
    return new("UICorner", { CornerRadius = UDim.new(0, r or 8) }, obj)
end

local function border(obj, color, thickness)
    return new("UIStroke", {
        Color = color or C.line,
        Thickness = thickness or 1,
        LineJoinMode = Enum.LineJoinMode.Round,
    }, obj)
end

local function label(parent, text, size, color, font, xAlign)
    return new("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = text,
        TextSize = size or 11,
        TextColor3 = color or C.t1,
        Font = font or Enum.Font.GothamMedium,
        TextXAlignment = xAlign or Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, parent)
end

local function lerpColor(a, b, t)
    return Color3.new(
        a.R + (b.R - a.R) * t,
        a.G + (b.G - a.G) * t,
        a.B + (b.B - a.B) * t
    )
end

local function tw(o, props, d)
    TweenService:Create(o,
        TweenInfo.new(d or 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        props
    ):Play()
end

-- ============================================================
-- lighting targets
-- Atmosphere has no Enabled property, so it is toggled with Density.
-- ============================================================
local function grab(className, name, extra)
    local found = Lighting:FindFirstChild(name)
    if found and found.ClassName == className then
        return found, false
    end
    local byClass = Lighting:FindFirstChildOfClass(className)
    if byClass then
        return byClass, false
    end
    local props = { Name = name }
    if extra then
        for k, v in pairs(extra) do
            props[k] = v
        end
    end
    return new(className, props, Lighting), true
end

local CC,    CC_NEW    = grab("ColorCorrectionEffect", "EvadeShaders_CC")
local BLOOM, BLOOM_NEW = grab("BloomEffect", "EvadeShaders_Bloom", { Intensity = 0 })
local SUN,   SUN_NEW   = grab("SunRaysEffect", "EvadeShaders_Sunrays", { Intensity = 0 })
local ATM,   ATM_NEW   = grab("Atmosphere", "EvadeShaders_Atmosphere")

-- effects we created ourselves must go back to "off" on restore,
-- not to whatever default the engine gave them
if ATM_NEW then
    ATM.Density = 0
end

local function snap(o, keys)
    local t = {}
    for _, k in ipairs(keys) do
        t[k] = o[k]
    end
    return t
end

local origCC    = snap(CC, { "Brightness", "Contrast", "Saturation", "TintColor", "Enabled" })
local origBloom = snap(BLOOM, { "Intensity", "Size", "Threshold", "Enabled" })
local origSun   = snap(SUN, { "Intensity", "Spread", "Enabled" })
local origATM   = snap(ATM, { "Density", "Offset", "Glare", "Haze", "Color" })
-- Atmosphere we created starts at 0; restoring must not fog the map in
if ATM_NEW then
    origATM.Density = 0
end
local origFOV   = (workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView) or 70

-- ============================================================
-- state
-- ============================================================
local COOL    = Color3.fromRGB(196, 214, 255)
local NEUTRAL = Color3.fromRGB(255, 250, 246)
local WARM    = Color3.fromRGB(255, 214, 170)

local function tintFromWarmth(w)
    if w < 0 then
        return lerpColor(NEUTRAL, COOL, -w)
    end
    return lerpColor(NEUTRAL, WARM, w)
end

local state = {
    Brightness = 0.06,
    Contrast = 0.16,
    Saturation = 0.20,
    Warmth = 0.25,
    BloomIntensity = 0.65,
    BloomSize = 26,
    BloomThreshold = 0.92,
    SunIntensity = 0.10,
    SunSpread = 0.16,
    Density = 0.34,
    Offset = 0.24,
    Glare = 0.12,
    Haze = 1.6,
    FOV = 70,
    Duration = 0.25,
    BloomOn = true,
    SunOn = true,
    AtmosOn = true,
    FOVMotion = true,
    activePreset = 1,
}

local PRESETS = {
    {
        name = "Joevan HD", sub = "Warm cinematic",
        sky = { Color3.fromRGB(47, 55, 70), Color3.fromRGB(110, 118, 136), Color3.fromRGB(169, 156, 140) },
        sun = Color3.fromRGB(255, 246, 226),
        far = Color3.fromRGB(39, 44, 54), near = Color3.fromRGB(18, 21, 27),
        road = Color3.fromRGB(42, 46, 55),
        values = {
            Brightness = 0.06, Contrast = 0.18, Saturation = 0.22, Warmth = 0.28,
            BloomIntensity = 0.70, BloomSize = 28, BloomThreshold = 0.90,
            SunIntensity = 0.12, SunSpread = 0.17, Density = 0.34, Offset = 0.24,
            Glare = 0.14, Haze = 1.8, FOV = 72,
        },
    },
    {
        name = "Pink Circus", sub = "Magenta dream",
        sky = { Color3.fromRGB(36, 22, 54), Color3.fromRGB(113, 59, 108), Color3.fromRGB(201, 124, 156) },
        sun = Color3.fromRGB(255, 233, 246),
        far = Color3.fromRGB(43, 24, 50), near = Color3.fromRGB(21, 14, 28),
        road = Color3.fromRGB(44, 26, 44),
        values = {
            Brightness = 0.12, Contrast = 0.10, Saturation = 0.42, Warmth = -0.10,
            BloomIntensity = 1.10, BloomSize = 40, BloomThreshold = 0.80,
            SunIntensity = 0.20, SunSpread = 0.22, Density = 0.46, Offset = 0.30,
            Glare = 0.24, Haze = 2.6, FOV = 76,
        },
    },
    {
        name = "Sunset Amber", sub = "Golden hour",
        sky = { Color3.fromRGB(59, 36, 24), Color3.fromRGB(141, 87, 49), Color3.fromRGB(235, 164, 92) },
        sun = Color3.fromRGB(255, 242, 206),
        far = Color3.fromRGB(44, 30, 24), near = Color3.fromRGB(23, 16, 16),
        road = Color3.fromRGB(51, 35, 26),
        values = {
            Brightness = 0.10, Contrast = 0.22, Saturation = 0.30, Warmth = 0.85,
            BloomIntensity = 0.95, BloomSize = 34, BloomThreshold = 0.85,
            SunIntensity = 0.24, SunSpread = 0.26, Density = 0.30, Offset = 0.20,
            Glare = 0.20, Haze = 2.2, FOV = 74,
        },
    },
    {
        name = "Tokyo Dusk", sub = "Violet haze",
        sky = { Color3.fromRGB(24, 27, 50), Color3.fromRGB(60, 55, 100), Color3.fromRGB(126, 109, 162) },
        sun = Color3.fromRGB(232, 226, 255),
        far = Color3.fromRGB(27, 29, 46), near = Color3.fromRGB(14, 15, 24),
        road = Color3.fromRGB(30, 32, 48),
        values = {
            Brightness = 0.04, Contrast = 0.20, Saturation = 0.16, Warmth = 0.05,
            BloomIntensity = 0.80, BloomSize = 32, BloomThreshold = 0.88,
            SunIntensity = 0.08, SunSpread = 0.14, Density = 0.40, Offset = 0.36,
            Glare = 0.10, Haze = 2.9, FOV = 78,
        },
    },
    {
        name = "Aurora Night", sub = "Cool teal",
        sky = { Color3.fromRGB(10, 26, 34), Color3.fromRGB(19, 67, 76), Color3.fromRGB(48, 127, 124) },
        sun = Color3.fromRGB(217, 255, 246),
        far = Color3.fromRGB(15, 31, 35), near = Color3.fromRGB(7, 15, 18),
        road = Color3.fromRGB(18, 34, 39),
        values = {
            Brightness = -0.04, Contrast = 0.14, Saturation = 0.10, Warmth = -0.65,
            BloomIntensity = 0.60, BloomSize = 24, BloomThreshold = 1.00,
            SunIntensity = 0.05, SunSpread = 0.12, Density = 0.28, Offset = 0.18,
            Glare = 0.08, Haze = 1.2, FOV = 74,
        },
    },
    {
        name = "Neon Green", sub = "Hyper vivid",
        sky = { Color3.fromRGB(16, 27, 13), Color3.fromRGB(44, 76, 24), Color3.fromRGB(114, 158, 48) },
        sun = Color3.fromRGB(235, 255, 196),
        far = Color3.fromRGB(22, 34, 15), near = Color3.fromRGB(10, 18, 8),
        road = Color3.fromRGB(22, 34, 15),
        values = {
            Brightness = 0.02, Contrast = 0.26, Saturation = 0.55, Warmth = -0.25,
            BloomIntensity = 1.30, BloomSize = 44, BloomThreshold = 0.76,
            SunIntensity = 0.16, SunSpread = 0.18, Density = 0.44, Offset = 0.30,
            Glare = 0.26, Haze = 2.4, FOV = 80,
        },
    },
}

-- registered before apply/restore so both can repaint controls
local syncers = {}
local function addSync(key, fn)
    syncers[key] = syncers[key] or {}
    table.insert(syncers[key], fn)
end
local function fire(key)
    for _, fn in ipairs(syncers[key] or {}) do
        fn(state[key])
    end
end

-- ============================================================
-- apply / restore
-- ============================================================
local function apply(t, d)
    d = d or t.Duration or 0.25
    local cam = workspace.CurrentCamera

    CC.Enabled = true
    tw(CC, {
        Brightness = t.Brightness,
        Contrast = t.Contrast,
        Saturation = t.Saturation,
        TintColor = tintFromWarmth(t.Warmth),
    }, d)

    BLOOM.Enabled = t.BloomOn
    tw(BLOOM, {
        Intensity = t.BloomOn and t.BloomIntensity or 0,
        Size = t.BloomSize,
        Threshold = t.BloomThreshold,
    }, d)

    SUN.Enabled = t.SunOn
    tw(SUN, {
        Intensity = t.SunOn and t.SunIntensity or 0,
        Spread = t.SunSpread,
    }, d)

    tw(ATM, {
        Density = t.AtmosOn and t.Density or 0,
        Offset = t.Offset,
        Glare = t.Glare,
        Haze = t.Haze,
        Color = tintFromWarmth(t.Warmth * 0.5),
    }, d)

    if cam and not t.FOVMotion then
        tw(cam, { FieldOfView = t.FOV }, d)
    end
end

local function restore()
    local cam = workspace.CurrentCamera

    tw(CC, {
        Brightness = origCC.Brightness,
        Contrast = origCC.Contrast,
        Saturation = origCC.Saturation,
        TintColor = origCC.TintColor,
    }, 0.3)
    CC.Enabled = origCC.Enabled

    BLOOM.Enabled = origBloom.Enabled
    tw(BLOOM, {
        Intensity = origBloom.Intensity,
        Size = origBloom.Size,
        Threshold = origBloom.Threshold,
    }, 0.3)

    SUN.Enabled = origSun.Enabled
    tw(SUN, { Intensity = origSun.Intensity, Spread = origSun.Spread }, 0.3)

    tw(ATM, {
        Density = origATM.Density,
        Offset = origATM.Offset,
        Glare = origATM.Glare,
        Haze = origATM.Haze,
        Color = origATM.Color,
    }, 0.3)

    if cam then
        tw(cam, { FieldOfView = origFOV }, 0.3)
    end

    -- stop the speed loop, otherwise it keeps overwriting the restored FOV
    state.FOVMotion = false
    fire("FOVMotion")
end

-- ============================================================
-- gui shell
-- ============================================================
local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
local prev = pg:FindFirstChild("EvadeShaders")
if prev then
    prev:Destroy()
end

local gui = new("ScreenGui", {
    Name = "EvadeShaders",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, pg)

local fit = new("Frame", {
    Size = UDim2.fromOffset(DESIGN_W, DESIGN_H),
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    BackgroundTransparency = 1,
}, gui)

local uiScale = new("UIScale", { Scale = 1 }, fit)

local main = new("Frame", {
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Active = true,          -- lets the whole window be dragged, not just the header
}, fit)
corner(main, 14)
border(main, C.line, 1)

-- ---------------- minimized badge ----------------
-- a small square mark instead of a long title bar
local MINI = 56

local mini = new("Frame", {
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    Visible = false,
    Active = true,
}, fit)
corner(mini, 14)
border(mini, C.line, 1)

local miniText = label(mini, "EVS", 13, C.t1, Enum.Font.GothamBold, Enum.TextXAlignment.Center)
miniText.Position = UDim2.new(0, 0, 0, 16)
miniText.Size = UDim2.new(1, 0, 0, 16)

local miniAccent = new("Frame", {
    Size = UDim2.fromOffset(16, 2),
    Position = UDim2.new(0.5, -8, 0, 35),
    BackgroundColor3 = C.accent,
    BorderSizePixel = 0,
}, mini)
corner(miniAccent, 2)

-- ---------------- sidebar ----------------
local side = new("Frame", {
    Size = UDim2.new(0, SIDE_W, 1, 0),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, main)

local mark = new("Frame", {
    Size = UDim2.fromOffset(26, 26),
    Position = UDim2.fromOffset(16, 16),
    BackgroundTransparency = 1,
}, side)
do
    local bars = { { 0.34, 0.30 }, { 0.62, 0.55 }, { 1.00, 1.00 } }
    for i, b in ipairs(bars) do
        local bar = new("Frame", {
            Size = UDim2.fromOffset(6, 26 * b[1]),
            Position = UDim2.new(0, (i - 1) * 9, 1, -26 * b[1]),
            BackgroundColor3 = C.t1,
            BackgroundTransparency = 1 - b[2],
            BorderSizePixel = 0,
        }, mark)
        corner(bar, 1)
    end
end

local hint = new("Frame", {
    Size = UDim2.fromOffset(SIDE_W - 28, 22),
    Position = UDim2.new(0, 14, 1, -34),
    BackgroundColor3 = C.panel,
    BorderSizePixel = 0,
}, side)
corner(hint, 5)
border(hint, C.line, 1)
label(hint, "RightShift", 9, C.t3, Enum.Font.Gotham, Enum.TextXAlignment.Center)

-- ---------------- content ----------------
local content = new("Frame", {
    Size = UDim2.new(1, -SIDE_W, 1, 0),
    Position = UDim2.fromOffset(SIDE_W, 0),
    BackgroundTransparency = 1,
}, main)

local header = new("Frame", {
    Size = UDim2.new(1, 0, 0, 44),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    Active = true,
}, content)
new("Frame", {
    Size = UDim2.new(1, 0, 0, 1),
    Position = UDim2.new(0, 0, 1, -1),
    BackgroundColor3 = C.line,
    BorderSizePixel = 0,
}, header)

local title = label(header, "Shader templates", 12, C.t1, Enum.Font.GothamBold)
title.Position = UDim2.fromOffset(16, 8)
title.Size = UDim2.new(1, -110, 0, 14)

local subtitle = label(header, "Pick a look", 10, C.t3, Enum.Font.Gotham)
subtitle.Position = UDim2.fromOffset(16, 24)
subtitle.Size = UDim2.new(1, -110, 0, 12)

local body = new("Frame", {
    Size = UDim2.new(1, 0, 1, -44),
    Position = UDim2.fromOffset(0, 44),
    BackgroundTransparency = 1,
    ClipsDescendants = true,
}, content)
new("UIPadding", {
    PaddingLeft = UDim.new(0, 16),
    PaddingRight = UDim.new(0, 16),
    PaddingTop = UDim.new(0, 10),
    PaddingBottom = UDim.new(0, 10),
}, body)

-- ============================================================
-- controls
-- ============================================================
local orderCount = {}

local function nextOrder(parent)
    orderCount[parent] = (orderCount[parent] or 0) + 1
    return orderCount[parent]
end

local function setVal(key, v)
    state[key] = v
    fire(key)
    apply(state, 0.08)
end

local function section(parent, text, addLine)
    local f = new("Frame", {
        Size = UDim2.new(1, 0, 0, SEC_H),
        BackgroundTransparency = 1,
        LayoutOrder = nextOrder(parent),
    }, parent)
    label(f, text, 9.5, C.t3)
    return f
end

local function sliderControl(parent, cfg)
    local wrap = new("Frame", {
        Size = UDim2.new(1, 0, 0, SL_H),
        BackgroundTransparency = 1,
        LayoutOrder = nextOrder(parent),
    }, parent)

    local head = new("Frame", {
        Size = UDim2.new(1, 0, 0, 12),
        BackgroundTransparency = 1,
    }, wrap)
    local nameLabel = label(head, cfg.label, 10.5, C.t2)
    nameLabel.Size = UDim2.new(1, -46, 1, 0)
    local val = label(head, "", 9.5, C.t3, Enum.Font.Gotham, Enum.TextXAlignment.Right)
    val.Position = UDim2.new(1, -46, 0, 0)
    val.Size = UDim2.fromOffset(46, 12)

    local hit = new("Frame", {
        Size = UDim2.new(1, 0, 0, 12),
        Position = UDim2.fromOffset(0, 10),
        BackgroundTransparency = 1,
        Active = true,
    }, wrap)
    hit:SetAttribute("control", true)

    local track = new("Frame", {
        Size = UDim2.new(1, 0, 0, 3),
        Position = UDim2.new(0, 0, 0.5, -1.5),
        BackgroundColor3 = C.track,
        BorderSizePixel = 0,
    }, hit)
    corner(track, 2)

    local fill = new("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = C.fill,
        BorderSizePixel = 0,
    }, track)
    corner(fill, 2)

    local knob = new("Frame", {
        Size = UDim2.fromOffset(9, 9),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        BackgroundColor3 = C.t1,
        BorderSizePixel = 0,
    }, track)
    corner(knob, 99)

    local function paint(v)
        local a = math.clamp((v - cfg.min) / (cfg.max - cfg.min), 0, 1)
        fill.Size = UDim2.new(a, 0, 1, 0)
        knob.Position = UDim2.new(a, 0, 0.5, 0)
        val.Text = cfg.format and cfg.format(v) or string.format("%.2f", v)
    end

    local dragging = false
    local function fromX(x)
        local barX = track.AbsolutePosition.X
        local barW = math.max(track.AbsoluteSize.X, 1)
        local a = math.clamp((x - barX) / barW, 0, 1)
        local v = cfg.min + (cfg.max - cfg.min) * a
        if cfg.step then
            v = math.floor(v / cfg.step + 0.5) * cfg.step
        end
        setVal(cfg.key, v)
    end

    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            fromX(input.Position.X)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            fromX(input.Position.X)
        end
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    addSync(cfg.key, paint)
    paint(state[cfg.key])
end

local function toggleControl(parent, cfg)
    local row = new("Frame", {
        Size = UDim2.new(1, 0, 0, TG_H),
        BackgroundTransparency = 1,
        LayoutOrder = nextOrder(parent),
    }, parent)
    local tl = label(row, cfg.label, 10.5, C.t2)
    tl.Size = UDim2.new(1, -36, 1, 0)

    local sw = new("Frame", {
        Size = UDim2.fromOffset(28, 15),
        Position = UDim2.new(1, -28, 0.5, -7.5),
        BackgroundColor3 = C.track,
        BorderSizePixel = 0,
        Active = true,
    }, row)
    sw:SetAttribute("control", true)
    corner(sw, 99)

    local knob = new("Frame", {
        Size = UDim2.fromOffset(11, 11),
        Position = UDim2.fromOffset(2, 2),
        BackgroundColor3 = C.t1,
        BorderSizePixel = 0,
    }, sw)
    corner(knob, 99)

    local function paint(v)
        tw(sw, { BackgroundColor3 = v and C.fill or C.track }, 0.14)
        knob.Position = v and UDim2.fromOffset(15, 2) or UDim2.fromOffset(2, 2)
    end

    sw.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            setVal(cfg.key, not state[cfg.key])
        end
    end)

    addSync(cfg.key, paint)
    paint(state[cfg.key])
end

local function button(parent, text, style, cb)
    local solid = style == "solid"
    local b = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 24),
        BackgroundColor3 = solid and C.t1 or C.raise,
        BorderSizePixel = 0,
        Text = text,
        TextSize = 10,
        TextColor3 = solid and Color3.fromRGB(19, 19, 22) or C.t2,
        Font = Enum.Font.GothamMedium,
        AutoButtonColor = false,
        LayoutOrder = nextOrder(parent),
    }, parent)
    corner(b, 7)
    if not solid then
        border(b, C.line, 1)
    end
    b.MouseEnter:Connect(function()
        b.BackgroundTransparency = solid and 0.1 or 0
    end)
    b.MouseLeave:Connect(function()
        b.BackgroundTransparency = 0
    end)
    b.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            cb()
        end
    end)
    return b
end

-- buttons live on the content frame, not the header, so pressing them
-- never starts a window drag
local function iconBtn(text, x, cb)
    local b = new("TextButton", {
        Size = UDim2.fromOffset(22, 22),
        Position = UDim2.new(1, x, 0, 11),
        BackgroundColor3 = C.card,
        BorderSizePixel = 0,
        Text = text,
        TextSize = 12,
        TextColor3 = C.t3,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
        ZIndex = 3,
    }, content)
    corner(b, 6)
    b.MouseEnter:Connect(function() b.TextColor3 = C.t1 end)
    b.MouseLeave:Connect(function() b.TextColor3 = C.t3 end)
    b.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            cb()
        end
    end)
    return b
end

-- ============================================================
-- preset thumbnail : same street, graded per preset
-- ============================================================
local function skyline(parent, p)
    local thumb = new("Frame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = p.sky[1],
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, parent)
    corner(thumb, 6)

    new("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, p.sky[1]),
            ColorSequenceKeypoint.new(0.58, p.sky[2]),
            ColorSequenceKeypoint.new(0.79, p.sky[3]),
            ColorSequenceKeypoint.new(1, p.road),
        }),
    }, thumb)

    local halo = new("Frame", {
        Size = UDim2.fromScale(0.62, 0.62),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.30, 0.58),
        BackgroundColor3 = p.sun,
        BackgroundTransparency = 0.86,
        BorderSizePixel = 0,
    }, thumb)
    corner(halo, 999)

    local glow = new("Frame", {
        Size = UDim2.fromScale(0.30, 0.30),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.30, 0.58),
        BackgroundColor3 = p.sun,
        BackgroundTransparency = 0.62,
        BorderSizePixel = 0,
    }, thumb)
    corner(glow, 999)

    local core = new("Frame", {
        Size = UDim2.fromScale(0.055, 0.10),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.30, 0.58),
        BackgroundColor3 = p.sun,
        BackgroundTransparency = 0.02,
        BorderSizePixel = 0,
    }, thumb)
    corner(core, 999)

    local farBars = {
        { 0.00, 0.08, 0.22 }, { 0.09, 0.06, 0.30 }, { 0.16, 0.07, 0.19 },
        { 0.37, 0.05, 0.27 }, { 0.44, 0.08, 0.18 }, { 0.53, 0.06, 0.31 },
        { 0.61, 0.04, 0.20 }, { 0.66, 0.09, 0.26 }, { 0.76, 0.06, 0.17 },
        { 0.83, 0.07, 0.28 }, { 0.91, 0.09, 0.20 },
    }
    for _, b in ipairs(farBars) do
        new("Frame", {
            Size = UDim2.fromScale(b[2], b[3]),
            Position = UDim2.new(b[1], 0, 1 - b[3], 0),
            BackgroundColor3 = p.far,
            BorderSizePixel = 0,
        }, thumb)
    end

    for _, b in ipairs({ { 0.00, 0.10, 0.40 }, { 0.90, 0.10, 0.42 } }) do
        new("Frame", {
            Size = UDim2.fromScale(b[2], b[3]),
            Position = UDim2.new(b[1], 0, 1 - b[3], 0),
            BackgroundColor3 = p.near,
            BorderSizePixel = 0,
        }, thumb)
    end

    new("Frame", {
        Size = UDim2.fromScale(1, 0.30),
        Position = UDim2.fromScale(0, 0.70),
        BackgroundColor3 = p.road,
        BorderSizePixel = 0,
    }, thumb)

    return thumb
end

-- ============================================================
-- page : Shaders  (templates only)
-- ============================================================
local pageFrames = {}
local tabButtons = {}
local setTab

local shadersPage = new("Frame", {
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Visible = false,
}, body)
pageFrames.Shaders = shadersPage

label(shadersPage, "6 templates · tap to apply", 10, C.t3).Size = UDim2.new(1, 0, 0, 14)

local CARD_W, CARD_H, CARD_GAP = 168, 122, 8
local cardStrokes = {}

local function paintSelection()
    for i, strokeObj in pairs(cardStrokes) do
        local on = (i == state.activePreset)
        strokeObj.Color = on and C.accent or C.line
        strokeObj.Transparency = on and 0.35 or 1
    end
    for i, card in pairs(shadersPage:GetChildren()) do
        local idx = card:GetAttribute("presetIndex")
        if idx then
            local sb = card:FindFirstChild("sub", true)
            if sb then
                sb.Text = (idx == state.activePreset) and "Applied" or PRESETS[idx].sub
                sb.TextColor3 = (idx == state.activePreset) and C.accent or C.t3
            end
        end
    end
end

local function applyPreset(index)
    local p = PRESETS[index]
    if not p then return end
    for k, v in pairs(p.values) do
        state[k] = v
    end
    state.activePreset = index
    for k in pairs(p.values) do
        fire(k)
    end
    apply(state, 0.4)
    paintSelection()
end

for i, p in ipairs(PRESETS) do
    local col = (i - 1) % 3
    local row = math.floor((i - 1) / 3)

    local card = new("TextButton", {
        Size = UDim2.fromOffset(CARD_W, CARD_H),
        Position = UDim2.fromOffset(col * (CARD_W + CARD_GAP), 22 + row * (CARD_H + CARD_GAP)),
        BackgroundColor3 = C.card,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
    }, shadersPage)
    corner(card, 9)
    cardStrokes[i] = border(card, C.line, 1)
    card:SetAttribute("presetIndex", i)

    local pad = new("Frame", {
        Size = UDim2.new(1, -6, 1, -6),
        Position = UDim2.fromOffset(3, 3),
        BackgroundTransparency = 1,
    }, card)

    local holder = new("Frame", {
        Size = UDim2.new(1, 0, 0, 92),
        BackgroundTransparency = 1,
    }, pad)
    skyline(holder, p)

    local nm = label(pad, p.name, 10, C.t1)
    nm.Position = UDim2.fromOffset(2, 95)
    nm.Size = UDim2.new(1, -4, 0, 12)

    local sb = label(pad, p.sub, 8.5, C.t3, Enum.Font.Gotham)
    sb.Name = "sub"
    sb.Position = UDim2.fromOffset(2, 107)
    sb.Size = UDim2.new(1, -4, 0, 10)

    card.MouseEnter:Connect(function()
        if state.activePreset ~= i then
            card.BackgroundColor3 = C.raise
        end
    end)
    card.MouseLeave:Connect(function()
        card.BackgroundColor3 = C.card
    end)
    card.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            applyPreset(i)
        end
    end)
end
paintSelection()

-- ============================================================
-- page : Tools  (every setting, two columns)
-- ============================================================
local toolsPage = new("Frame", {
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Visible = false,
}, body)
pageFrames.Tools = toolsPage

local COL_W = 248
local COL_GAP = 24

local colL = new("Frame", {
    Size = UDim2.fromOffset(COL_W, 0),
    BackgroundTransparency = 1,
}, toolsPage)
new("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 4),
}, colL)
colL.AutomaticSize = Enum.AutomaticSize.Y

local colR = new("Frame", {
    Size = UDim2.fromOffset(COL_W, 0),
    Position = UDim2.fromOffset(COL_W + COL_GAP, 0),
    BackgroundTransparency = 1,
}, toolsPage)
new("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 4),
}, colR)
colR.AutomaticSize = Enum.AutomaticSize.Y

-- left : blending + warmth + actions
section(colL, "Blending")
sliderControl(colL, { key = "BloomIntensity", label = "Bloom intensity", min = 0, max = 2, step = 0.05 })
sliderControl(colL, { key = "BloomSize", label = "Bloom size", min = 0, max = 60, step = 1,
    format = function(v) return string.format("%d", v) end })
sliderControl(colL, { key = "Contrast", label = "Contrast", min = -0.3, max = 0.6, step = 0.01 })
sliderControl(colL, { key = "Duration", label = "Fade speed", min = 0.1, max = 1.2, step = 0.05,
    format = function(v) return string.format("%.2fs", v) end })

section(colL, "Warmth")
sliderControl(colL, { key = "Warmth", label = "Color temperature", min = -1, max = 1, step = 0.02,
    format = function(v) return string.format("%+.2f", v) end })

button(colL, "Remove / restore", "ghost", restore)
button(colL, "Hide UI", "solid", function()
    gui.Enabled = false
end)

-- right : lighting + atmosphere
section(colR, "Lighting")
sliderControl(colR, { key = "Brightness", label = "Brightness", min = -0.2, max = 0.4, step = 0.01 })
sliderControl(colR, { key = "Saturation", label = "Saturation", min = -0.5, max = 1, step = 0.02 })
sliderControl(colR, { key = "SunIntensity", label = "Sun rays", min = 0, max = 1, step = 0.02 })
sliderControl(colR, { key = "SunSpread", label = "Ray spread", min = 0, max = 1, step = 0.01 })

section(colR, "Atmosphere")
sliderControl(colR, { key = "Density", label = "Fog density", min = 0, max = 1, step = 0.02 })
sliderControl(colR, { key = "Haze", label = "Haze", min = 0, max = 6, step = 0.1,
    format = function(v) return string.format("%.1f", v) end })
sliderControl(colR, { key = "Glare", label = "Glare", min = 0, max = 1, step = 0.02 })

-- bottom strip : motion + modules
local BOTTOM_H = 96

local divider = new("Frame", {
    Size = UDim2.new(1, 0, 0, 1),
    Position = UDim2.new(0, 0, 1, -BOTTOM_H),
    BackgroundColor3 = C.line,
    BorderSizePixel = 0,
}, toolsPage)

local bottomHost = new("Frame", {
    Size = UDim2.new(1, 0, 0, BOTTOM_H),
    Position = UDim2.new(0, 0, 1, -BOTTOM_H),
    BackgroundTransparency = 1,
}, toolsPage)

local bottomL = new("Frame", {
    Size = UDim2.fromOffset(COL_W, 0),
    Position = UDim2.fromOffset(0, 8),
    BackgroundTransparency = 1,
}, bottomHost)
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, bottomL)

local bottomR = new("Frame", {
    Size = UDim2.fromOffset(COL_W, 0),
    Position = UDim2.fromOffset(COL_W + COL_GAP, 8),
    BackgroundTransparency = 1,
}, bottomHost)
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, bottomR)

section(bottomL, "Motion")
toggleControl(bottomL, { key = "FOVMotion", label = "Speed FOV motion" })
sliderControl(bottomL, { key = "FOV", label = "Camera FOV", min = 50, max = 100, step = 1,
    format = function(v) return string.format("%d", v) end })

section(bottomR, "Modules")
toggleControl(bottomR, { key = "BloomOn", label = "Bloom" })
toggleControl(bottomR, { key = "SunOn", label = "Sun rays" })
toggleControl(bottomR, { key = "AtmosOn", label = "Atmosphere" })

-- ============================================================
-- sidebar tabs
-- ============================================================
setTab = function(name)
    for n, p in pairs(pageFrames) do
        p.Visible = (n == name)
    end
    for n, t in pairs(tabButtons) do
        local on = (n == name)
        t.bar.Visible = on
        t.text.TextColor3 = on and C.t1 or C.t3
        t.btn.BackgroundTransparency = on and 0 or 1
        for _, child in ipairs(t.icon:GetChildren()) do
            if child:IsA("Frame") then
                child.BackgroundColor3 = on and C.t1 or C.t3
            end
        end
    end
end

local function makeTab(name, y, kind)
    local btn = new("Frame", {
        Size = UDim2.fromOffset(SIDE_W - 20, 36),
        Position = UDim2.fromOffset(10, y),
        BackgroundColor3 = C.raise,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Active = true,
    }, side)
    corner(btn, 8)

    local bar = new("Frame", {
        Size = UDim2.fromOffset(2, 16),
        Position = UDim2.fromOffset(0, 10),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        Visible = false,
    }, btn)
    corner(bar, 2)

    local icon = new("Frame", {
        Size = UDim2.fromOffset(14, 14),
        Position = UDim2.fromOffset(12, 11),
        BackgroundTransparency = 1,
    }, btn)

    if kind == "grid" then
        for _, pos in ipairs({
            UDim2.fromOffset(0, 0), UDim2.fromOffset(8, 0),
            UDim2.fromOffset(0, 8), UDim2.fromOffset(8, 8),
        }) do
            corner(new("Frame", {
                Size = UDim2.fromOffset(6, 6),
                Position = pos,
                BackgroundColor3 = C.t3,
                BorderSizePixel = 0,
            }, icon), 1)
        end
    else
        for i = 1, 3 do
            new("Frame", {
                Size = UDim2.fromOffset(14, 1),
                Position = UDim2.fromOffset(0, (i - 1) * 4 + 2),
                BackgroundColor3 = C.t3,
                BorderSizePixel = 0,
            }, icon)
            corner(new("Frame", {
                Size = UDim2.fromOffset(3, 3),
                Position = UDim2.fromOffset(({ 10, 5, 9 })[i], (i - 1) * 4 + 1),
                BackgroundColor3 = C.t3,
                BorderSizePixel = 0,
            }, icon), 2)
        end
    end

    local txt = label(btn, name, 11, C.t3)
    txt.Position = UDim2.fromOffset(34, 0)
    txt.Size = UDim2.new(1, -34, 1, 0)

    tabButtons[name] = { btn = btn, bar = bar, icon = icon, text = txt }

    local function activate()
        setTab(name)
    end
    btn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            activate()
        end
    end)
    return btn
end

-- ============================================================
-- speed FOV motion
-- ============================================================
task.spawn(function()
    while gui.Parent do
        local cam = workspace.CurrentCamera
        if state.FOVMotion and cam then
            local char = Players.LocalPlayer.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local speed = hum and hum.WalkSpeed or 0
            local moving = hum and hum.MoveDirection.Magnitude > 0.1
            local goal = state.FOV
            if moving and speed > 0 then
                goal = math.min(state.FOV + 8, 100) + math.min(speed / 16, 2)
            end
            cam.FieldOfView = cam.FieldOfView + (goal - cam.FieldOfView) * 0.12
        end
        task.wait(0.03)
    end
end)

-- ============================================================
-- drag the window from anywhere on its body
-- ============================================================
local dragging, dragStart, startPos = false, nil, nil
local dragMoved, dragOnMini = false, false
local setMinimized   -- assigned in boot, used by the drag release handler

do
    -- controls that handle their own input must not start a drag
    local NO_DRAG = {
        TextButton = true,
        ScrollingFrame = true,
    }

    local function isControl(instance)
        local node = instance
        while node and node ~= main and node ~= mini do
            if NO_DRAG[node.ClassName] then
                return true
            end
            -- sliders and toggles mark themselves with an attribute
            if node:GetAttribute("control") then
                return true
            end
            node = node.Parent
        end
        return false
    end

    -- Which of our objects sits under a screen point? Frames with Active = true
    -- swallow the press, so a per-frame InputBegan only ever fires on the few
    -- uncovered spots. Asking the PlayerGui what is actually on top works
    -- everywhere in the window.
    local function topObjectAt(x, y)
        local ok, list = pcall(function()
            return pg:GetGuiObjectsAtPosition(x, y)
        end)
        if not ok or type(list) ~= "table" then
            return nil
        end
        for _, obj in ipairs(list) do
            -- skip anything inside a hidden branch (the collapsed main, a
            -- page that is not showing) in case the executor reports it
            local shown = true
            local vis = obj
            while vis and vis ~= gui do
                if vis:IsA("GuiObject") and vis.Visible == false then
                    shown = false
                    break
                end
                vis = vis.Parent
            end
            local node = obj
            while node and node ~= gui do
                node = node.Parent
            end
            if shown and node == gui then
                return obj
            end
        end
        return nil
    end

    -- the press must land on the window, otherwise clicking in the game
    -- world would start dragging it
    local function overWindow(x, y)
        local p, s = fit.AbsolutePosition, fit.AbsoluteSize
        if not p or not s then return false end
        return x >= p.X and x <= p.X + s.X and y >= p.Y and y <= p.Y + s.Y
    end

    -- gameProcessed is not used here on purpose: an Active frame or a button
    -- marks the click as processed, which is exactly where a drag has to work.
    UIS.InputBegan:Connect(function(input)
        if not gui.Enabled then return end
        if not (input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch) then
            return
        end
        local x, y = input.Position.X, input.Position.Y
        if isControl(topObjectAt(x, y)) then
            return
        end
        if not overWindow(x, y) then
            return
        end
        dragging = true
        dragMoved = false
        dragOnMini = mini.Visible == true
        dragStart = input.Position
        startPos = fit.Position
    end)

    UIS.InputChanged:Connect(function(input)
        if not dragging then return end
        if not (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
            return
        end
        local d = input.Position - dragStart
        -- a few pixels of slack so a tap is not read as a drag
        if math.abs(d.X) > 4 or math.abs(d.Y) > 4 then
            dragMoved = true
        end
        -- fit is scaled by UIScale, so screen pixels must be divided
        -- by that scale to land under the finger
        local s = uiScale.Scale or 1
        fit.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + d.X / s,
            startPos.Y.Scale, startPos.Y.Offset + d.Y / s
        )
    end)

    UIS.InputEnded:Connect(function(input)
        if not dragging then return end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
            and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end
        -- a tap on the badge (no movement) restores the window
        if dragOnMini and not dragMoved then
            setMinimized(false)
        end
        dragging = false
        dragOnMini = false
    end)
end

-- ============================================================
-- viewport fit
-- ============================================================
local function refit()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize
    local w = fit.Size.X.Offset
    local h = fit.Size.Y.Offset
    if w < 1 or h < 1 then return end
    local s = math.min(1, (vp.X - 32) / w, (vp.Y - 32) / h)
    uiScale.Scale = math.max(s, 0.35)
end

local function watchCamera()
    local cam = workspace.CurrentCamera
    if cam then
        cam:GetPropertyChangedSignal("ViewportSize"):Connect(refit)
    end
    refit()
end

watchCamera()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)

UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        gui.Enabled = not gui.Enabled
    end
end)

-- ============================================================
-- boot
-- ============================================================
makeTab("Shaders", 58, "grid")
makeTab("Tools", 100, "lines")

local minimized = false

function setMinimized(v)
    minimized = v
    fit.Size = v and UDim2.fromOffset(MINI, MINI) or UDim2.fromOffset(DESIGN_W, DESIGN_H)
    main.Visible = not v
    mini.Visible = v
    refit()
end

iconBtn("−", -64, function()
    setMinimized(true)
end)
iconBtn("×", -38, function()
    gui.Enabled = false
end)

-- tapping the badge is handled by the drag system: a tap without
-- movement restores the window, a drag just moves the badge

setTab("Shaders")
apply(state, 0.5)
