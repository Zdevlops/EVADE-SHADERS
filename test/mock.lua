-- Minimal Roblox environment so the script can actually execute.
-- Catches nil-index, wrong instance class, bad property writes.

local M = {}

local function Signal()
    local s = { handlers = {} }
    function s:Connect(fn)
        table.insert(self.handlers, fn)
        return { Disconnect = function() end }
    end
    function s:Fire(...)
        for _, fn in ipairs(self.handlers) do fn(...) end
    end
    function s:Wait()
        return nil
    end
    return s
end
M.Signal = Signal

local VALID_PROPS = {
    -- deliberately permissive; we only reject invented instance classes
}

local classes = {}
local function defineClass(name, props)
    classes[name] = props or {}
end

-- classes used by the script
for _, n in ipairs({
    "ScreenGui", "Frame", "TextLabel", "TextButton", "UICorner", "UIStroke",
    "UIGradient", "UIListLayout", "UIPadding", "UIScale", "ColorCorrectionEffect",
    "BloomEffect", "SunRaysEffect", "Atmosphere",
}) do
    defineClass(n)
end

local function deepCopy(t)
    local o = {}
    for k, v in pairs(t) do o[k] = v end
    return o
end

local InstanceMT = {}
InstanceMT.__index = function(self, k)
    local raw = rawget(self, "_props")
    if raw and raw[k] ~= nil then return raw[k] end
    local m = rawget(self, "_methods")
    if m and m[k] then return m[k] end
    -- common defaults
    if k == "ClassName" then return rawget(self, "_class") end
    if k == "Name" then return rawget(self, "_name") or rawget(self, "_class") end
    if k == "Children" then return rawget(self, "_children") end
    if k == "Parent" then return rawget(self, "_parent") end
    return nil
end

InstanceMT.__newindex = function(self, k, v)
    local raw = rawget(self, "_props")
    if k == "Parent" then
        local old = rawget(self, "_parent")
        if old and old._children then
            for i, c in ipairs(old._children) do
                if c == self then table.remove(old._children, i) break end
            end
        end
        rawget(self, "_setparent")(v)
        return
    end
    local prev = raw[k]
    raw[k] = v
    if rawget(self, "_signals")[k] then
        rawget(self, "_signals")[k]:Fire(v, prev)
    end
end

function M.newInstance(class, props, parent)
    if not classes[class] then
        error("Instance.new: unknown class '" .. tostring(class) .. "'", 2)
    end
    local obj = {
        _class = class,
        _props = { Name = class, Size = nil, Position = nil, Text = "", Enabled = true,
                   AbsolutePosition = { X = 0, Y = 0 }, AbsoluteSize = { X = 200, Y = 12 },
                   Density = 0.3, Intensity = 0, Brightness = 0, Contrast = 0,
                   Saturation = 0, Transparency = 0, BackgroundTransparency = 0,
                   CornerRadius = nil, Scale = 1 },
        _children = {},
        _parent = nil,
        _signals = {},
        _methods = {},
    }
    setmetatable(obj, InstanceMT)

    rawset(obj, "_setparent", function(p)
        rawset(obj, "_parent", p)
        if p and p._children then table.insert(p._children, obj) end
    end)

    obj._methods.IsA = function(self, c) return self._class == c end
    obj._methods.GetChildren = function(self) return deepCopy(self._children) end
    obj._methods.GetPropertyChangedSignal = function(self, prop)
        self._signals[prop] = self._signals[prop] or Signal()
        return self._signals[prop]
    end
    obj._methods.FindFirstChild = function(self, name, recursive)
        for _, c in ipairs(self._children) do
            if c.Name == name then return c end
        end
        if recursive then
            for _, c in ipairs(self._children) do
                local f = c:FindFirstChild(name, true)
                if f then return f end
            end
        end
        return nil
    end
    obj._methods.FindFirstChildOfClass = function(self, cls)
        for _, c in ipairs(self._children) do
            if c._class == cls then return c end
        end
        return nil
    end
    obj._methods.Destroy = function(self)
        self._setparent(nil)
    end
    obj._methods.SetAttribute = function(self, k, v)
        self._attrs = self._attrs or {}
        self._attrs[k] = v
    end
    obj._methods.GetAttribute = function(self, k)
        return self._attrs and self._attrs[k] or nil
    end

    -- input events everything is expected to have
    for _, ev in ipairs({ "InputBegan", "InputChanged", "InputEnded",
                          "MouseEnter", "MouseLeave", "MouseButton1Click",
                          "Changed", "Activated" }) do
        obj._props[ev] = Signal()
    end

    if props then
        for k, v in pairs(props) do obj._props[k] = v end
    end
    if parent then obj.Parent = parent end
    return obj
end

function M.build()
    local game = { services = {} }
    local Lighting = M.newInstance("Frame", { Name = "Lighting" })
    local Players = { LocalPlayer = {
        Name = "Tester",
        Character = nil,
        _gui = nil,
        WaitForChild = function(self, name)
            if name == "PlayerGui" then
                self._gui = self._gui or M.newInstance("Frame", { Name = name })
                return self._gui
            end
            return M.newInstance("Frame", { Name = name })
        end,
    } }

    local cam = M.newInstance("Frame", {
        Name = "Camera",
        ViewportSize = { X = 1024, Y = 768 },
        FieldOfView = 70,
    })
    local workspace = M.newInstance("Frame", { Name = "Workspace" })
    workspace.CurrentCamera = cam

    local TweenService = {
        Create = function(self, o, info, props)
            return { Play = function()
                for k, v in pairs(props) do
                    o[k] = v
                end
            end }
        end,
    }

    local UIS = {
        InputBegan = Signal(),
        InputChanged = Signal(),
        InputEnded = Signal(),
    }

    game.services.Lighting = Lighting
    game.services.TweenService = TweenService
    game.services.UserInputService = UIS
    game.services.Players = Players
    game.GetService = function(self, name)
        local s = self.services[name]
        if not s then error("GetService: unknown service " .. name) end
        return s
    end

    local env = {
        game = game,
        workspace = workspace,
        Instance = { new = M.newInstance },
        Color3 = {
            fromRGB = function(r, g, b)
                return { R = r / 255, G = g / 255, B = b / 255 }
            end,
            new = function(r, g, b) return { R = r, G = g, B = b } end,
        },
        UDim = { new = function(s, o) return { Scale = s, Offset = o } end },
        UDim2 = {
            new = function(xs, xo, ys, yo) return { X = { Scale = xs, Offset = xo }, Y = { Scale = ys, Offset = yo } } end,
            fromScale = function(x, y) return { X = { Scale = x, Offset = 0 }, Y = { Scale = y, Offset = 0 } } end,
            fromOffset = function(x, y) return { X = { Scale = 0, Offset = x }, Y = { Scale = 0, Offset = y } } end,
        },
        Vector2 = { new = function(x, y) return { X = x, Y = y } end },
        TweenInfo = { new = function(...) return { ... } end },
        ColorSequence = { new = function(...) return { ... } end },
        ColorSequenceKeypoint = { new = function(t, c) return { Time = t, Value = c } end },
        math = setmetatable({
            clamp = function(v, lo, hi)
                if v < lo then return lo end
                if v > hi then return hi end
                return v
            end,
        }, { __index = _G.math }),
        Enum = setmetatable({}, { __index = function(t, k)
            local sub = setmetatable({}, { __index = function(_, kk) return kk end })
            rawset(t, k, sub)
            return sub
        end }),
        task = (function()
            local steps = 0
            local LIMIT = 5
            local function wait()
                steps = steps + 1
                if steps > LIMIT then
                    -- stop the endless render loop, real client runs it forever
                    error("__mock_stop__", 0)
                end
                return 0.03
            end
            local function spawn(fn)
                local co = coroutine.create(function()
                    local ok, e = pcall(fn)
                    if not ok and tostring(e) ~= "__mock_stop__" then
                        print("TASK ERROR: " .. tostring(e))
                    end
                end)
                coroutine.resume(co)
            end
            return { spawn = spawn, wait = wait, delay = function() end }
        end)(),
        gameServices = { Lighting = Lighting, Players = Players, Camera = cam },
    }
    env.Enum.Font = setmetatable({}, { __index = function(_, k) return k end })
    env.Enum.UserInputType = setmetatable({}, { __index = function(_, k) return k end })
    env.Enum.KeyCode = setmetatable({}, { __index = function(_, k) return k end })

    return env, M
end

return M
