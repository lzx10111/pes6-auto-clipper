---@diagnostic disable: duplicate-doc-field

---@class ClipMetadataData
---@field teamSide string
---@field teamName string
---@field playerSlot integer
---@field playerName string
---@field playType string
---@field timestamp integer
---@field matchTime string
---@field matchPeriod string
---@field recordingTime string
---@field recordingSec number

---@class ClipMetadata
---@field data ClipMetadataData
---@field history ClipMetadataData[]
local ClipMetadata = {
    data = {
        teamSide = "N/A",
        teamName = "Unknown",
        playerSlot = 0,
        playerName = "",
        playType = "Open Play",
        timestamp = 0,
        matchTime = "00:00",
        matchPeriod = "",
        recordingTime = "Not Recording",
        recordingSec = 0.0
    },
    history = {}
}

---Updates current metadata and appends a snapshot to the history list.
---@param params table
function ClipMetadata:push(params)
    if not params then return end

    for key, value in pairs(params) do
        if self.data[key] ~= nil then
            self.data[key] = value
        end
    end

    local snapshot = {}
    for key, value in pairs(self.data) do
        snapshot[key] = value
    end
    table.insert(self.history, snapshot)
end

---Clears the recorded event history.
function ClipMetadata:clear()
    self.history = {}
end

---Formats the latest metadata entry into a readable console string.
---@return string
function ClipMetadata:format()
    local d = self.data
    return string.format(
        "[%d] [Rec: %s] [%s | %s] [%s] Slot %d - %s | %s (%s)",
        d.timestamp,
        d.recordingTime,
        d.matchPeriod,
        d.matchTime,
        d.playType,
        d.playerSlot,
        d.playerName,
        d.teamName,
        d.teamSide
    )
end

---Escapes quotes and backslashes for safe Lua string serialization.
---@param str any
---@return string
local function escapeLuaStr(str)
    local escaped = tostring(str or ""):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n")
    return escaped
end

---Exports the current ClipMetadata.history table to a loadable Lua file.
---@param filePath string
---@return boolean success, string message, integer count
function ClipMetadata:exportHistory(filePath)
    if not self.history or #self.history == 0 then
        return false, "History is empty. Nothing to export.", 0
    end

    local file, err = io.open(filePath, "w")
    if not file then
        return false, "Failed to open file for writing: " .. tostring(err), 0
    end

    file:write("return {\n")
    for _, ev in ipairs(self.history) do
        file:write(string.format(
            '    { teamSide = "%s", teamName = "%s", playerSlot = %d, playerName = "%s", playType = "%s", timestamp = %d, matchTime = "%s", matchPeriod = "%s", recordingTime = "%s", recordingSec = %.3f },\n',
            escapeLuaStr(ev.teamSide),
            escapeLuaStr(ev.teamName),
            tonumber(ev.playerSlot) or -1,
            escapeLuaStr(ev.playerName),
            escapeLuaStr(ev.playType),
            tonumber(ev.timestamp) or 0,
            escapeLuaStr(ev.matchTime),
            escapeLuaStr(ev.matchPeriod),
            escapeLuaStr(ev.recordingTime),
            tonumber(ev.recordingSec) or 0.0
        ))
    end
    file:write("}\n")
    file:close()

    return true, filePath, #self.history
end

---Imports a previously exported history Lua file into ClipMetadata.history.
---@param filePath string
---@return boolean success, string message, integer count
function ClipMetadata:importHistory(filePath)
    local chunk, err = loadfile(filePath)
    if not chunk then
        return false, "Failed to load history file: " .. tostring(err), 0
    end

    local ok, loadedTable = pcall(chunk)
    if not ok or type(loadedTable) ~= "table" then
        return false, "Invalid history file format: " .. tostring(loadedTable), 0
    end

    if #loadedTable == 0 then
        return false, "History file contains no events.", 0
    end

    self.history = loadedTable
    self.data = loadedTable[#loadedTable]

    return true, filePath, #self.history
end

return ClipMetadata
