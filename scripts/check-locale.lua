-- Fails when code uses a locale key that Locales/enUS.lua doesn't define (CLAUDE.md → Conventions).
--   lua scripts/check-locale.lua [root]
-- Only literal keys are checked (L.KEY, L["KEY"]). Keys built at runtime, like L["COND_" .. name],
-- are covered by the Explainer strings spec instead.
local M = {}

local CODE_DIRS = { "Core", "UI", "Debug", "Macro", "Model" }

local function readLines(path)
    local f = io.open(path, "r")
    if not f then
        return nil
    end
    local lines = {}
    for line in f:lines() do
        lines[#lines + 1] = line
    end
    f:close()
    return lines
end

-- Calls fn(key) for every literal key on a line: L.KEY and L["KEY"].
local function eachKey(line, fn)
    for key in line:gmatch("%f[%w_]L%.([%a_][%w_]*)") do
        fn(key)
    end
    for key in line:gmatch("%f[%w_]L%[\"([^\"]+)\"%]") do
        fn(key)
    end
end

local function luaFiles(root)
    local files = {}
    for _, dir in ipairs(CODE_DIRS) do
        local p = io.popen('find "' .. root .. "/" .. dir .. '" -name "*.lua" 2>/dev/null | sort')
        for path in p:lines() do
            files[#files + 1] = path
        end
        p:close()
    end
    return files
end

local function clean(path)
    return (path:gsub("^%./", ""))
end

-- Returns an array of "file:line KEY" for every missing key, in file and line order.
function M.check(root)
    root = root or "."
    local defined = {}
    for _, line in ipairs(readLines(root .. "/Locales/enUS.lua") or {}) do
        local key = line:match("^%s*L%.([%a_][%w_]*)%s*=") or line:match("^%s*L%[\"([^\"]+)\"%]%s*=")
        if key then
            defined[key] = true
        end
    end
    local missing = {}
    for _, path in ipairs(luaFiles(root)) do
        for n, line in ipairs(readLines(path)) do
            eachKey(line, function(key)
                if not defined[key] then
                    missing[#missing + 1] = clean(path) .. ":" .. n .. " " .. key
                end
            end)
        end
    end
    return missing
end

if arg and arg[0] and arg[0]:match("check%-locale%.lua$") then
    local missing = M.check(arg[1])
    for _, entry in ipairs(missing) do
        io.stderr:write("missing locale key: " .. entry .. "\n")
    end
    os.exit(#missing == 0 and 0 or 1)
end

return M
