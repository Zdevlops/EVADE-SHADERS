-- Executes the shader script against the mock and reports failures.
-- Lua 5.4: use _ENV instead of setfenv.

package.path = package.path .. ";" .. arg[0]:gsub("[^/]+$", "") .. "?.lua"

local mock = require("mock")
local env = mock.build()

-- the sandbox _ENV needs the standard library, like a Roblox script has
for _, k in ipairs({ "pairs", "ipairs", "next", "type", "tostring", "tonumber",
                     "select", "error", "assert", "pcall", "xpcall", "setmetatable",
                     "getmetatable", "rawget", "rawset", "rawequal", "unpack",
                     "string", "table", "math", "coroutine", "os", "utf8" }) do
    if env[k] == nil then env[k] = _G[k] end
end

local path = arg[1] or "../evade-shaders.lua"
local f = assert(io.open(path, "r"))
local src = f:read("a")
f:close()

local chunk, err = load(src, "@" .. path, "t", env)
if not chunk then
    print("LOAD ERROR: " .. tostring(err))
    os.exit(1)
end

local ok, runErr = pcall(chunk)
if ok then
    print("RUN OK")
else
    print("RUN ERROR: " .. tostring(runErr))
    os.exit(1)
end
