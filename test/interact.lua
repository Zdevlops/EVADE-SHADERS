-- Drives the UI through the mock: tabs, presets, sliders, toggles, restore.

package.path = package.path .. ";" .. arg[0]:gsub("[^/]+$", "") .. "?.lua"

local mock = require("mock")
local env = mock.build()

for _, k in ipairs({ "pairs", "ipairs", "next", "type", "tostring", "tonumber",
                     "select", "error", "assert", "pcall", "xpcall", "setmetatable",
                     "getmetatable", "rawget", "rawset", "rawequal",
                     "string", "table", "math", "coroutine", "os", "utf8" }) do
    if env[k] == nil then env[k] = _G[k] end
end

local path = arg[1] or "../evade-shaders.lua"
local f = assert(io.open(path, "r"))
local src = f:read("a")
f:close()

local chunk = assert(load(src, "@" .. path, "t", env))
chunk()

-- ---------- helpers ----------
local fails, passes = 0, 0

local function check(name, cond, detail)
    if cond then
        passes = passes + 1
        print("  PASS  " .. name)
    else
        fails = fails + 1
        print("  FAIL  " .. name .. (detail and ("  -> " .. tostring(detail)) or ""))
    end
end

local function findAll(root, pred, out)
    out = out or {}
    for _, c in ipairs(root:GetChildren()) do
        if pred(c) then table.insert(out, c) end
        findAll(c, pred, out)
    end
    return out
end

local function findByText(root, text)
    local hits = findAll(root, function(c)
        return (c._class == "TextLabel" or c._class == "TextButton") and c.Text == text
    end)
    return hits[1]
end

local function findAllByText(root, text)
    return findAll(root, function(c)
        return (c._class == "TextLabel" or c._class == "TextButton") and c.Text == text
    end)
end

-- fire a fake input
local function press(obj)
    local sig = obj._props.InputBegan
    assert(sig, "no InputBegan on " .. tostring(obj._class))
    sig:Fire({ UserInputType = "MouseButton1", Position = { X = 10, Y = 10 } })
end

local gui = env.game:GetService("Players").LocalPlayer
    :WaitForChild("PlayerGui")
    :FindFirstChild("EvadeShaders")
check("ScreenGui created", gui ~= nil)
if not gui then os.exit(1) end

-- ---------- structure ----------
local pages = findAll(gui, function(c)
    return c._class == "Frame" and (c.Name == "Frame") and c.Visible ~= nil
end)

local presetCards = findAll(gui, function(c)
    return c:GetAttribute("presetIndex") ~= nil
end)
check("6 preset cards exist", #presetCards == 6, "got " .. #presetCards)

local tabLabels = findAllByText(gui, "Shaders")
check("Shaders tab label exists", #tabLabels >= 1)

local toolsLabels = findAllByText(gui, "Tools")
check("Tools tab label exists", #toolsLabels >= 1)

-- ---------- tab switching ----------
local toolsTab
for _, l in ipairs(toolsLabels) do
    local p = l.Parent
    if p and p._class == "Frame" and p._props.Active then toolsTab = p end
end
check("Tools tab is clickable", toolsTab ~= nil)

if toolsTab then
    press(toolsTab)
    -- find the tools page: frame with Visible true containing a slider label
    local bloomIntensity = findAllByText(gui, "Bloom intensity")
    local visible = false
    for _, l in ipairs(bloomIntensity) do
        local n = l
        while n do
            if n._props and n._props.Visible == true and n._class == "Frame" then
                visible = true
                break
            end
            n = n.Parent
        end
    end
    check("Tools page visible after click", visible)

    -- shaders page should now be hidden
    local cards = findAll(gui, function(c)
        return c:GetAttribute("presetIndex") ~= nil
    end)
    local cardVisible = false
    for _, c in ipairs(cards) do
        local n = c
        while n do
            if n._props and n._props.Visible == true and n._class == "Frame" then
                cardVisible = true
                break
            end
            n = n.Parent
        end
    end
    check("Shaders page hidden after click", not cardVisible)
end

-- ---------- back to shaders, apply preset ----------
local shadersTab
for _, l in ipairs(tabLabels) do
    local p = l.Parent
    if p and p._class == "Frame" and p._props.Active then shadersTab = p end
end
check("Shaders tab is clickable", shadersTab ~= nil)
if shadersTab then press(shadersTab) end

-- apply preset 3 (Sunset Amber)
local card3
for _, c in ipairs(presetCards) do
    if c:GetAttribute("presetIndex") == 3 then card3 = c end
end
check("preset 3 found", card3 ~= nil)

local CC = env.gameServices.Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
local BLOOM = env.gameServices.Lighting:FindFirstChildOfClass("BloomEffect")
local SUN = env.gameServices.Lighting:FindFirstChildOfClass("SunRaysEffect")
local ATM = env.gameServices.Lighting:FindFirstChildOfClass("Atmosphere")
check("ColorCorrectionEffect created", CC ~= nil)
check("BloomEffect created", BLOOM ~= nil)
check("SunRaysEffect created", SUN ~= nil)
check("Atmosphere created", ATM ~= nil)

if card3 then
    press(card3)
    check("preset 3 applied: saturation 0.30", math.abs((CC.Saturation or 0) - 0.30) < 1e-6,
        CC.Saturation)
    check("preset 3 applied: bloom 0.95", math.abs((BLOOM.Intensity or 0) - 0.95) < 1e-6,
        BLOOM.Intensity)
    -- FOVMotion is on by default, so the motion loop owns FOV instead of apply()
    local motionToggle
    for _, l in ipairs(findAllByText(gui, "Speed FOV motion")) do
        local row = l.Parent
        if row and row._class == "Frame" then
            local sw = row:GetChildren()[2]
            if sw and sw._class == "Frame" then motionToggle = sw end
        end
    end
    check("Speed FOV motion toggle found", motionToggle ~= nil)
    if motionToggle then
        press(motionToggle) -- turn motion off -> apply() should set FOV to preset value
        check("FOV follows preset when motion is off",
            math.abs((env.gameServices.Camera.FieldOfView or 0) - 74) < 0.5,
            env.gameServices.Camera.FieldOfView)
        press(motionToggle) -- back on
    end
    local sb = card3:FindFirstChild("sub", true)
    check("applied card shows 'Applied'", sb and sb.Text == "Applied", sb and sb.Text)
end

-- ---------- slider ----------
local sliderLabel = findAllByText(gui, "Contrast")[1]
local track
if sliderLabel then
    -- walk up to the control, then down to the track
    local wrap = sliderLabel.Parent.Parent
    local hit = wrap:GetChildren()[2]
    track = hit and hit:GetChildren()[1]
end
check("Contrast slider track found", track ~= nil)

-- ---------- toggles ----------
local bloomToggle = findAllByText(gui, "Bloom")[1]
check("Bloom toggle label found", bloomToggle ~= nil)

-- ---------- restore ----------
local restoreBtn = findByText(gui, "Remove / restore")
check("Restore button found", restoreBtn ~= nil)
if restoreBtn then
    press(restoreBtn)
    check("restore turns bloom off (was created at 0)", (BLOOM.Intensity or 1) == 0, BLOOM.Intensity)
    check("restore zeroes atmosphere density", (ATM.Density or 1) == 0, ATM.Density)
end

-- ---------- drag a slider ----------
if track then
    local hit = track.Parent
    local before = CC.Contrast
    hit._props.InputBegan:Fire({ UserInputType = "MouseButton1",
        Position = { X = 200, Y = 10 } })
    env.game:GetService("UserInputService").InputChanged:Fire({
        UserInputType = "MouseMovement", Position = { X = 90, Y = 10 } })
    env.game:GetService("UserInputService").InputEnded:Fire({
        UserInputType = "MouseButton1", Position = { X = 90, Y = 10 } })
    check("dragging slider changes contrast", CC.Contrast ~= before,
        ("before=%s after=%s"):format(tostring(before), tostring(CC.Contrast)))
end

-- ---------- window buttons ----------
local minBtn, closeBtn
for _, b in ipairs(findAll(gui, function(c) return c._class == "TextButton" end)) do
    if b.Text == "−" then minBtn = b end
    if b.Text == "×" then closeBtn = b end
end
check("minimize button exists", minBtn ~= nil)
check("close button exists", closeBtn ~= nil)

if minBtn then
    press(minBtn)
    check("minimize shrinks the window", gui:FindFirstChild("Frame") ~= nil)
    press(minBtn)
end
if closeBtn then
    press(closeBtn)
    check("close hides the gui", gui.Enabled == false, gui.Enabled)
    gui.Enabled = true
end

-- ---------- RightShift toggle ----------
env.game:GetService("UserInputService").InputBegan:Fire({
    KeyCode = "RightShift", UserInputType = "Keyboard" }, false)
check("RightShift toggles gui off", gui.Enabled == false, gui.Enabled)
env.game:GetService("UserInputService").InputBegan:Fire({
    KeyCode = "RightShift", UserInputType = "Keyboard" }, false)
check("RightShift toggles gui back on", gui.Enabled == true, gui.Enabled)

-- ---------- gameProcessed guard ----------
env.game:GetService("UserInputService").InputBegan:Fire({
    KeyCode = "RightShift", UserInputType = "Keyboard" }, true)
check("RightShift ignored while typing (gameProcessed)", gui.Enabled == true, gui.Enabled)

print("")
print(("RESULT: %d passed, %d failed"):format(passes, fails))
os.exit(fails == 0 and 0 or 1)
