---@diagnostic disable: duplicate-doc-field

local ClipConfig = require("ClipConfig")

---@class ClipConfigStorage
---@field filePath string
local ClipConfigStorage = {
    filePath = "config.lua"
}

---Serializes a primitive config value as valid Lua literal syntax.
---@param value any
---@return string
local function serializeValue(value)
    local valueType = type(value)
    if valueType == "boolean" or valueType == "number" then
        return tostring(value)
    end
    return string.format("%q", tostring(value))
end

---Sets the config file path (defaults to "config.lua" next to LuaRunner.exe / main.lua).
---@param customPath? string
function ClipConfigStorage:init(customPath)
    if type(customPath) == "string" and customPath ~= "" then
        self.filePath = customPath
    end
end

---Loads saved settings into ClipConfig if config.lua exists; otherwise keeps defaults.
---@return boolean loaded, string message
function ClipConfigStorage:load()
    local chunk, loadErr = loadfile(self.filePath)
    if not chunk then
        -- File does not exist yet (or cannot be read): keep ClipConfig defaults silently
        return false, tostring(loadErr)
    end

    local ok, savedData = pcall(chunk)
    if not ok or type(savedData) ~= "table" then
        return false, "Invalid config file format: " .. tostring(savedData)
    end

    ClipConfig:update(savedData)
    return true, self.filePath
end

---Writes current ClipConfig.data keys sorted alphabetically to config.lua.
---@return boolean success, string resultMessage
function ClipConfigStorage:save()
    local file, err = io.open(self.filePath, "w")
    if not file then
        return false, "Failed to write config file: " .. tostring(err)
    end

    local keys = {}
    for k in pairs(ClipConfig.data) do
        table.insert(keys, k)
    end
    table.sort(keys)

    file:write("return {\n")
    for _, k in ipairs(keys) do
        file:write(string.format("    %s = %s,\n", k, serializeValue(ClipConfig.data[k])))
    end
    file:write("}\n")
    file:close()

    return true, self.filePath
end

return ClipConfigStorage