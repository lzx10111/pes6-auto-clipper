-- =========================================================================
-- forms (Portable Component Bundle for lua-engine-form)
-- =========================================================================

---@class pes6_auto_clipperNames
---@field AutoClipper string # Target form Name: "frmAutoClipper"

---@class pes6_auto_clipper_AutoClipperActions
---@field getCommands fun(self: pes6_auto_clipper_AutoClipperActions): table Exposes the AutoClipper console commands table as a public FormManager action.

---@diagnostic disable: duplicate-set-field, duplicate-doc-field

local ExternalProcessReader = (function()
---@diagnostic disable: duplicate-doc-field

---@class ExternalProcessReader
---@field PROCESS_VM_READ integer
---@field PROCESS_QUERY_INFORMATION integer
---@field memBuffer integer|nil
---@field cachedPid integer|nil
---@field cachedHandle integer|nil
---@field cachedModule string|nil
---@field cachedBaseAddr integer|nil
local ExternalProcessReader = {
    PROCESS_VM_READ = 0x0010,
    PROCESS_QUERY_INFORMATION = 0x0400,
    memBuffer = nil,
    cachedPid = nil,
    cachedHandle = nil,
    cachedModule = nil,
    cachedBaseAddr = nil
}

---@diagnostic disable-next-line: undefined-global
local IS_LUA_RUNNER = (_lz ~= nil and autoAssemble == nil)

---Allocates a 16-byte buffer inside Cheat Engine's own local process memory once.
---@return integer bufferAddress
function ExternalProcessReader:getBuffer()
    if not self.memBuffer then
        ---@diagnostic disable-next-line: undefined-global
        autoAssemble([[
            alloc(ceObsReadBuf, 16)
            registersymbol(ceObsReadBuf)
        ]], true)
        ---@diagnostic disable-next-line: undefined-global
        self.memBuffer = getAddress("ceObsReadBuf", true)
    end
    return self.memBuffer
end

---Closes any cached process handle cleanly.
function ExternalProcessReader:releaseHandle()
    if not IS_LUA_RUNNER and self.cachedHandle and self.cachedHandle ~= 0 then
        ---@diagnostic disable-next-line: undefined-global
        executeCodeLocalEx("CloseHandle", self.cachedHandle)
    end
    self.cachedHandle = nil
    self.cachedPid = nil
    self.cachedBaseAddr = nil
end

---Finds and caches the base address and open read handle of an external process.
---@param processName string
---@param moduleName string
---@return integer|nil baseAddress, integer|nil handle
function ExternalProcessReader:getCachedProcessContext(processName, moduleName)
    ---@diagnostic disable-next-line: undefined-global
    local pid = getProcessIDFromProcessName(processName)
    if not pid or pid == 0 then
        self:releaseHandle()
        return nil, nil
    end

    if self.cachedPid == pid and self.cachedHandle and self.cachedModule == moduleName and self.cachedBaseAddr then
        return self.cachedBaseAddr, self.cachedHandle
    end

    self:releaseHandle()

    ---@diagnostic disable-next-line: undefined-global
    local modules = enumModules(pid)
    if not modules then
        return nil, nil
    end

    local targetLower = string.lower(moduleName)
    local foundBase = nil
    for _, mod in ipairs(modules) do
        if string.lower(mod.Name) == targetLower then
            foundBase = mod.Address
            break
        end
    end

    if not foundBase then
        return nil, nil
    end

    if IS_LUA_RUNNER then
        self.cachedPid = pid
        self.cachedHandle = pid
        self.cachedModule = moduleName
        self.cachedBaseAddr = foundBase
        return foundBase, pid
    end

    local access = self.PROCESS_VM_READ | self.PROCESS_QUERY_INFORMATION
    ---@diagnostic disable-next-line: undefined-global
    local hProcess = executeCodeLocalEx("OpenProcess", access, 0, pid)
    if not hProcess or hProcess == 0 then
        return nil, nil
    end

    self.cachedPid = pid
    self.cachedHandle = hProcess
    self.cachedModule = moduleName
    self.cachedBaseAddr = foundBase

    return foundBase, hProcess
end

---Checks if the external process is currently open and readable.
---@param processName string
---@param moduleName string
---@return boolean
function ExternalProcessReader:isProcessReady(processName, moduleName)
    local baseAddr, hProcess = self:getCachedProcessContext(processName, moduleName)
    return (baseAddr ~= nil and hProcess ~= nil)
end

---Reads a single byte from an external process at (moduleName + offset) using cached handles.
---@param processName string
---@param moduleName string
---@param offset integer
---@return integer|nil byteValue
function ExternalProcessReader:readExternalByte(processName, moduleName, offset)
    local baseAddr, hProcess = self:getCachedProcessContext(processName, moduleName)
    if not baseAddr or not hProcess then
        return nil
    end

    local targetAddress = baseAddr + offset

    if IS_LUA_RUNNER then
        ---@diagnostic disable-next-line: undefined-global
        local val = readProcessByte(self.cachedPid, targetAddress)
        if val ~= nil then
            return val
        end
        self:releaseHandle()
        return nil
    end

    local buf = self:getBuffer()

    ---@diagnostic disable-next-line: undefined-global
    writeQwordLocal(buf, 0)
    ---@diagnostic disable-next-line: undefined-global
    writeQwordLocal(buf + 8, 0)

    ---@diagnostic disable-next-line: undefined-global
    local ok = executeCodeLocalEx(
        "ReadProcessMemory",
        hProcess,
        targetAddress,
        buf,
        1,
        buf + 8
    )

    if ok and ok ~= 0 then
        ---@diagnostic disable-next-line: undefined-global
        return readBytesLocal(buf, 1)
    end

    -- If read failed (e.g. OBS was closed), invalidate cache so next poll re-acquires cleanly
    self:releaseHandle()
    return nil
end

return ExternalProcessReader
end)()

local ClipConfig = (function()
---@diagnostic disable: duplicate-doc-field

---@class ClipConfigData
---@field includeReplaySaveMenu boolean Include the replay save menu duration in the clip instead of cutting when it opens
---@field includeSetPieces boolean Keep walking backward across set pieces instead of stopping at them
---@field opponentPossessionsBeforeGoal integer Number of prior opponent touches to include before recovery
---@field prePaddingSec number Extra seconds added before the start of the clip
---@field postPaddingSec number Extra seconds added at the end of the clip
---@field preferredTeam string Export only goal clips for this team side ("Home"/"Away") or team name ("" = all)
---@field outputDir string Directory path where CSV and history files will be saved
---@field fileName string Fallback CSV filename
---@field historyFileName string Fallback history Lua filename
---@field autoExportCsv boolean Automatically export LosslessCut CSV when OBS recording stops
---@field autoSaveHistory boolean Automatically save raw event history (.lua) when OBS recording stops
---@field logPossessions boolean Log possession, set-piece, goal and replay events to the console
---@field logPhaseChanges boolean Log match phase transitions to the console
---@field logGameplayActive boolean Log active/paused gameplay transitions to the console
---@field logStoppageTime boolean Log when stoppage time starts to the console

---@class ClipConfig
---@field data ClipConfigData
---@field lastExportedPath string
local ClipConfig = {
    lastExportedPath = "",
    data = {
        includeReplaySaveMenu = false,
        includeSetPieces = true,
        opponentPossessionsBeforeGoal = 2,
        prePaddingSec = 1.0,
        postPaddingSec = 0,
        preferredTeam = "",
        outputDir = os.getenv("TEMP") or "C:\\Temp",
        fileName = "pes6_autoclipper_losslesscut.csv",
        historyFileName = "pes6_autoclipper_history.lua",
        autoExportCsv = true,
        autoSaveHistory = true,
        logPossessions = true,
        logPhaseChanges = true,
        logGameplayActive = false,
        logStoppageTime = false
    }
}

---Updates one or more configuration fields.
---@param params table
function ClipConfig:update(params)
    if not params then return end

    for key, value in pairs(params) do
        if self.data[key] ~= nil then
            self.data[key] = value
        end
    end
end

return ClipConfig
end)()

local ClipLogger = (function()
---@diagnostic disable: duplicate-doc-field

local ClipConfig = ClipConfig

---@class ClipLogger
---@field console Console|nil
local ClipLogger = {
    console = nil
}

-- Centralized color palette (Lazarus BGR format: 0xBBGGRR)
local COLORS = {
    PES6_INFO  = 0x000000, -- Black for PES 6 engine status
    OBS_INFO   = 0x804000, -- Dark steel blue for OBS sync & auto-export
    POSSESSION = 0x006400, -- Dark green for regular ball possessions
    GOAL       = 0x800080  -- Dark purple to highlight goals
}

---Injects the initialized Console instance from the app's entry point.
---@param consoleInstance Console
function ClipLogger.init(consoleInstance)
    ClipLogger.console = consoleInstance
end

---Logs general PES 6 engine status messages ([PES6]).
---@param message string
function ClipLogger.pes6(message)
    if ClipLogger.console then
        ClipLogger.console.custom("PES6", message, COLORS.PES6_INFO)
    end
end

---Logs OBS recording sync and auto-export messages ([OBS]).
---@param message string
function ClipLogger.obs(message)
    if ClipLogger.console then
        ClipLogger.console.custom("OBS", message, COLORS.OBS_INFO)
    end
end

---Logs possession or replay events respecting ClipConfig.data.logPossessions.
---@param formattedLine string
function ClipLogger.possession(formattedLine)
    if ClipLogger.console and ClipConfig.data.logPossessions then
        ClipLogger.console.custom("DATA", formattedLine, COLORS.POSSESSION)
    end
end

---Logs a formatted goal line highlighted in dark purple (always visible).
---@param formattedLine string
function ClipLogger.goal(formattedLine)
    if ClipLogger.console then
        ClipLogger.console.custom("DATA", formattedLine, COLORS.GOAL)
    end
end

---Optional shortcuts so other modules only need to require ClipLogger.
---@param message string
---@param command? string
function ClipLogger.system(message, command)
    if ClipLogger.console then
        ClipLogger.console.system(message, command)
    end
end

---@param message string
function ClipLogger.error(message)
    if ClipLogger.console then
        ClipLogger.console.error(message)
    end
end

return ClipLogger
end)()

local ClipConfigStorage = (function()
---@diagnostic disable: duplicate-doc-field

local ClipConfig = ClipConfig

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
end)()

local ClipMetadata = (function()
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

end)()

local ClipFileHelper = (function()
local ClipConfig = ClipConfig

---@class ClipFileHelper
local ClipFileHelper = {}

---Sanitizes team names for safe Windows filenames.
---@param name string
---@return string
local function sanitizeFilePart(name)
    local cleaned = name:gsub('[\\/:%*%?"<>|]', ""):gsub("%s+", "_"):match("^_*(.-)_*$")
    return cleaned or ""
end

---Extracts Home vs Away team names slug from recorded history events.
---@param history ClipMetadataData[]|nil
---@return string
local function resolveMatchSlug(history)
    if type(history) ~= "table" then return "" end

    local homeName, awayName = nil, nil
    for _, ev in ipairs(history) do
        if ev.teamSide == "Home" and ev.teamName and ev.teamName ~= "Unknown" then
            homeName = sanitizeFilePart(ev.teamName)
        elseif ev.teamSide == "Away" and ev.teamName and ev.teamName ~= "Unknown" then
            awayName = sanitizeFilePart(ev.teamName)
        end
        if homeName and homeName ~= "" and awayName and awayName ~= "" then
            return homeName .. "_vs_" .. awayName
        end
    end

    return ""
end

---Returns the full normalized path inside ClipConfig.data.outputDir for a given filename.
---@param customFileName? string
---@return string
function ClipFileHelper:buildFullPath(customFileName)
    local dir = ClipConfig.data.outputDir:gsub("[\\/]+$", "")
    local targetName = (customFileName and customFileName ~= "")
        and customFileName
        or ClipConfig.data.fileName
    return dir .. "\\" .. targetName
end

---Builds a dynamic OBS-aligned filename: "YYYY-MM-DD HH-MM-SS_Home_vs_Away_autoclipper[suffix]".
---Falls back to data.fileName / data.historyFileName if timestamp is unavailable.
---@param history ClipMetadataData[]|nil
---@param startDateStr? string
---@param suffix? string e.g. ".csv" or "_history.lua"
---@return string
function ClipFileHelper:buildDynamicFileName(history, startDateStr, suffix)
    local extSuffix = suffix or ".csv"
    local datePrefix = (type(startDateStr) == "string" and startDateStr ~= "")
        and startDateStr
        or tostring(os.date("%Y-%m-%d %H-%M-%S"))

    if not datePrefix or datePrefix == "" then
        return (extSuffix == "_history.lua") and ClipConfig.data.historyFileName or ClipConfig.data.fileName
    end

    local matchSlug = resolveMatchSlug(history)
    if matchSlug ~= "" then
        return string.format("%s_%s_autoclipper%s", datePrefix, matchSlug, extSuffix)
    end

    return string.format("%s_autoclipper%s", datePrefix, extSuffix)
end

return ClipFileHelper
end)()

local ClipBuilder = (function()
---@diagnostic disable: duplicate-doc-field

local ClipFileHelper = ClipFileHelper

---@class ClipSegment
---@field startSec number
---@field endSec number
---@field label string

---@class ClipBuilder
local ClipBuilder = {}

local SET_PIECE_TYPES = {
    ["Free Kick"] = true,
    ["Throw-In"] = true,
    ["Corner Kick"] = true,
    ["Penalty Kick"] = true,
    ["Offside Free Kick"] = true,
    ["Goal Kick"] = true
}

---Sanitizes clip labels so they are valid LosslessCut CSV names and Windows filenames.
---@param text string
---@return string
local function sanitizeLabel(text)
    return text
        :gsub(":", "-")
        :gsub(",", " ")
        :gsub('[\\/%*%?"<>|]', "")
        :gsub("%s+", " ")
        :match("^%s*(.-)%s*$")
end

---Normalizes period string (strips " (Added)" so regulation and added time stay in the same half).
---@param period string
---@return string
local function normalizeHalf(period)
    local normalized = (period or ""):gsub("%s*%(Added%)", "")
    return normalized
end

---Returns true when the goal matches config.preferredTeam (empty string includes all teams).
---@param entry ClipMetadataData
---@param preferredTeam? string
---@return boolean
local function matchesPreferredTeam(entry, preferredTeam)
    if type(preferredTeam) ~= "string" then
        return true
    end

    local filter = preferredTeam:match("^%s*(.-)%s*$"):lower()
    if filter == "" or filter == "all" then
        return true
    end

    local side = (entry.teamSide or ""):lower()
    local name = (entry.teamName or ""):lower()
    return side == filter or name == filter
end

---Builds all goal clip segments from ClipMetadata.history using ClipConfig rules.
---@param history ClipMetadataData[]
---@param config ClipConfigData
---@return ClipSegment[]
function ClipBuilder:buildGoalClips(history, config)
    local segments = {}
    if not history or #history == 0 then
        return segments
    end

    local homeGoals = 0
    local awayGoals = 0

    for i, entry in ipairs(history) do
        if entry.playType == "Goal" then
            local scoringSide = entry.teamSide
            if scoringSide == "Home" then
                homeGoals = homeGoals + 1
            elseif scoringSide == "Away" then
                awayGoals = awayGoals + 1
            end

            if matchesPreferredTeam(entry, config.preferredTeam) then
                local scoreTag = string.format("[%d-%d]", homeGoals, awayGoals)
                local goalHalf = normalizeHalf(entry.matchPeriod)

                -- 1. Walk backward to find N prior opponent possessions (recovery point)
                local startIndex = i
                local opponentTouchesFound = 0
                local detectedSetPiece = nil

                for j = i - 1, 1, -1 do
                    local prev = history[j]
                    -- Stop walking back if we crossed into a previous half/period
                    if normalizeHalf(prev.matchPeriod) ~= goalHalf then
                        break
                    end

                    startIndex = j

                    if SET_PIECE_TYPES[prev.playType] and not detectedSetPiece then
                        detectedSetPiece = prev.playType
                    end

                    if prev.teamSide ~= "N/A" and prev.teamSide ~= scoringSide then
                        opponentTouchesFound = opponentTouchesFound + 1
                        if opponentTouchesFound >= config.opponentPossessionsBeforeGoal then
                            break
                        end
                    end
                end

                -- 2. Walk forward to find clip end (Replay Save Menu or Kick-Off)
                local endSec = entry.recordingSec + (config.includeReplaySaveMenu and 18.0 or 4.0)
                local replayEndSec = nil
                local kickOffEndSec = nil

                for k = i + 1, #history do
                    local nextEntry = history[k]
                    if nextEntry.recordingSec > entry.recordingSec then
                        if nextEntry.playType == "Replay" and not replayEndSec then
                            replayEndSec = nextEntry.recordingSec
                        elseif nextEntry.playType ~= "Replay" then
                            kickOffEndSec = nextEntry.recordingSec
                            break
                        end
                    end
                end

                if config.includeReplaySaveMenu then
                    if kickOffEndSec then endSec = kickOffEndSec end
                else
                    if replayEndSec then
                        endSec = replayEndSec
                    elseif kickOffEndSec then
                        endSec = kickOffEndSec
                    end
                end

                -- 3. Apply configurable padding (clamped >= 0)
                local rawStart = history[startIndex].recordingSec or entry.recordingSec
                local finalStart = math.max(0.0, rawStart - config.prePaddingSec)
                local finalEnd = math.max(finalStart + 0.5, endSec + config.postPaddingSec)

                -- 4. Build descriptive clip label with set-piece, scorer, team, and live score
                local setPieceTag = detectedSetPiece and ("[" .. detectedSetPiece .. "] ") or ""
                local hasScorer = entry.playerName and entry.playerName ~= "Unknown" and entry.playerName ~= "Undefined"
                local scorerPart = hasScorer and (" " .. entry.playerName) or ""

                local rawLabel = string.format(
                    "%s %s - %sGoal%s (%s) %s",
                    entry.matchPeriod,
                    entry.matchTime,
                    setPieceTag,
                    scorerPart,
                    entry.teamName,
                    scoreTag
                )

                table.insert(segments, {
                    startSec = finalStart,
                    endSec = finalEnd,
                    label = sanitizeLabel(rawLabel)
                })
            end
        end
    end

    return segments
end

---Exports built segments into a LosslessCut-compatible CSV file.
---@param history ClipMetadataData[]
---@param clipConfig ClipConfig
---@param customFullPath? string
---@return boolean success, string resultMessage, integer clipCount
function ClipBuilder:exportCsv(history, clipConfig, customFullPath)
    local cfg = clipConfig.data
    local segments = self:buildGoalClips(history, cfg)

    if #segments == 0 then
        return false, "No goal clips found in history to export.", 0
    end

    local fullPath = (customFullPath and customFullPath ~= "")
        and customFullPath
        or ClipFileHelper:buildFullPath()

    local file, err = io.open(fullPath, "w")
    if not file then
        return false, "Failed to open CSV file: " .. tostring(err), 0
    end

    for _, seg in ipairs(segments) do
        -- LosslessCut CSV format: start_seconds,end_seconds,label
        file:write(string.format("%.3f,%.3f,%s\n", seg.startSec, seg.endSec, seg.label))
    end

    file:close()
    return true, fullPath, #segments
end

return ClipBuilder

end)()

local RecordingSync = (function()
---@diagnostic disable: duplicate-doc-field

local ExternalProcessReader = ExternalProcessReader
local ClipConfig = ClipConfig
local ClipMetadata = ClipMetadata
local ClipBuilder = ClipBuilder
local ClipFileHelper = ClipFileHelper
local ClipLogger = ClipLogger

---@class RecordingSync
---@field isRecording boolean
---@field recordingStartMs integer|nil
---@field recordingStartDateStr string
---@field baseEpochMs integer
---@field baseTick integer
---@field obsPollCounter integer
---@field initialPollDone boolean
---@field preExistingWarned boolean
local RecordingSync = {
    isRecording = false,
    recordingStartMs = nil,
    recordingStartDateStr = "",
    baseEpochMs = os.time() * 1000,
    ---@diagnostic disable-next-line: undefined-global
    baseTick = getTickCount(),
    obsPollCounter = 0,
    initialPollDone = false,
    preExistingWarned = false
}

---Resets initial sync guard state (call when OBS or PES 6 re-attaches).
function RecordingSync:resetSyncGuard()
    self.initialPollDone = false
    self.preExistingWarned = false
end

---Returns monotonic epoch time in milliseconds.
---@return integer
function RecordingSync:getTimestampMs()
    ---@diagnostic disable-next-line: undefined-global
    return self.baseEpochMs + (getTickCount() - self.baseTick)
end

---Starts the video recording clock at 00:00.000 and captures OBS-style timestamp.
function RecordingSync:start()
    if not self.isRecording then
        self.isRecording = true
        self.recordingStartMs = self:getTimestampMs()
        self.recordingStartDateStr = tostring(os.date("%Y-%m-%d %H-%M-%S"))
        ClipLogger.obs(string.format("Recording sync started (00:00.000) [%s].", self.recordingStartDateStr))
    end
end

---Stops the video recording clock and auto-exports CSV and history if enabled.
function RecordingSync:stop()
    if self.isRecording then
        self.isRecording = false
        ClipLogger.obs("Recording sync stopped.")

        local cfg = ClipConfig.data
        local history = ClipMetadata.history

        if history and #history > 0 then
            if cfg.autoSaveHistory then
                local histName = ClipFileHelper:buildDynamicFileName(history, self.recordingStartDateStr, "_history.lua")
                local histPath = ClipFileHelper:buildFullPath(histName)
                local histOk, savedHistPath, evCount = ClipMetadata:exportHistory(histPath)
                if histOk then
                    ClipLogger.obs(string.format("Auto-saved %d history event(s) -> %s", evCount, savedHistPath))
                else
                    ClipLogger.error("Auto-save history failed: " .. tostring(savedHistPath))
                end
            end

            if cfg.autoExportCsv then
                local csvName = ClipFileHelper:buildDynamicFileName(history, self.recordingStartDateStr, ".csv")
                local csvPath = ClipFileHelper:buildFullPath(csvName)
                local csvOk, res, clipCount = ClipBuilder:exportCsv(history, ClipConfig, csvPath)

                if csvOk then
                    ClipConfig.lastExportedPath = res
                    ClipLogger.obs(string.format("Auto-exported %d clip(s) -> %s", clipCount, res))
                else
                    ClipLogger.obs("Auto-export CSV skipped: " .. tostring(res))
                end
            end
        end
    end

    self.recordingStartMs = nil
    self.recordingStartDateStr = ""
end

---Polls OBS Studio recording state (~every 300ms) and updates sync automatically.
---Blocks out-of-sync capture and alerts the user if OBS was already recording on attach.
function RecordingSync:pollObs()
    self.obsPollCounter = self.obsPollCounter + 1
    if self.obsPollCounter < 3 then return end

    self.obsPollCounter = 0
    local obsRecFlag = ExternalProcessReader:readExternalByte("obs64.exe", "obs64.exe", 0x42E909)
    if obsRecFlag == nil then return end

    -- First check upon attaching: warn if OBS is already mid-recording
    if not self.initialPollDone then
        if obsRecFlag == 1 then
            if not self.preExistingWarned then
                self.preExistingWarned = true
                ClipLogger.error("OBS is ALREADY recording! Stop and start a new recording in OBS to sync at 00:00.000.")
            end
            return
        end
        self.initialPollDone = true
    end

    if obsRecFlag == 1 and not self.isRecording then
        self:start()
    elseif obsRecFlag == 0 and self.isRecording then
        self:stop()
    end
end

---Returns formatted video elapsed time ("MM:SS.mmm") and total seconds.
---@return string formattedTime, number elapsedSec
function RecordingSync:getRecordingTime()
    if not self.isRecording or not self.recordingStartMs then
        return "Not Recording", 0.0
    end

    local elapsedMs = math.max(0, self:getTimestampMs() - self.recordingStartMs)
    local totalSec = elapsedMs / 1000.0
    local mins = math.floor(totalSec / 60)
    local secs = totalSec % 60

    return string.format("%02d:%06.3f", mins, secs), totalSec
end

return RecordingSync
end)()

local MatchEventDetector = (function()
---@diagnostic disable: duplicate-doc-field

local ClipLogger = ClipLogger

---@class MatchEventDetector
---@field goalLogged boolean
---@field replayLogged boolean
---@field awaitingGoalReplay boolean
---@field wasOffside boolean
---@field lastHomeGoals integer
---@field lastAwayGoals integer
local MatchEventDetector = {
    goalLogged = false,
    replayLogged = false,
    awaitingGoalReplay = false,
    wasOffside = false,
    lastHomeGoals = 0,
    lastAwayGoals = 0
}

---Checks if a goal event just happened and resolves scoring side, scorer ID, scorer name, and play type ("Goal" or "No Goal").
---@param reader MatchMemoryReader
---@return boolean isGoal, string teamSide, integer playerId, string playerName, string playType
function MatchEventDetector:checkGoalScored(reader)
    local state = reader:getStateReader()
    if not state or state.inMatch ~= 1 then
        self.goalLogged = false
        self.lastHomeGoals = 0
        self.lastAwayGoals = 0
        return false, "N/A", -1, "Unknown", "N/A"
    end

    ---@diagnostic disable-next-line: undefined-global
    local goalFlag = readByte("pes6.exe+3689F39") or 0

    if goalFlag == 0 then
        self.goalLogged = false
        return false, "N/A", -1, "Unknown", "N/A"
    end

    if goalFlag == 1 and not self.goalLogged then
        self.goalLogged = true
        self.awaitingGoalReplay = true

        -- 1. Official scoring team from matchSummaryStats (updated -62ms before goalFlag)
        local matchApi = reader.matchApi
        local stats = matchApi and matchApi.matchSummaryStats
        local scoringSide = "N/A"

        if stats and type(stats.setData) == "function" then
            stats:setData()
            local curHome = (stats.home and stats.home.goalsTotal) or self.lastHomeGoals
            local curAway = (stats.away and stats.away.goalsTotal) or self.lastAwayGoals

            if curHome > self.lastHomeGoals then
                scoringSide = "Home"
            elseif curAway > self.lastAwayGoals then
                scoringSide = "Away"
            end

            self.lastHomeGoals = curHome
            self.lastAwayGoals = curAway
        end

        -- 2. Exact scorer from pes6.exe+37E1281 (1..11 Left pitch side, 12..22 Right pitch side)
        ---@diagnostic disable-next-line: undefined-global
        local scorerByte = readByte("pes6.exe+37E1281") or 0
        local scorerSide, scorerId, scorerName = "N/A", -1, "Unknown"
        if scorerByte >= 1 and scorerByte <= 22 then
            local isLeftPitch = (scorerByte <= 11)
            local period = state.periodIndicator or 0
            -- In 2nd Half (1) and ET 2nd Half (3), Home and Away swap pitch sides
            local sidesSwapped = (period == 1 or period == 3)

            if sidesSwapped then
                scorerSide = isLeftPitch and "Away" or "Home"
            else
                scorerSide = isLeftPitch and "Home" or "Away"
            end

            local lineupSlot = isLeftPitch and scorerByte or (scorerByte - 11)
            scorerId = reader:readPlayerId(scorerSide, lineupSlot)
            scorerName = reader:readPlayerName(scorerSide, scorerId)
        end

        local playType = "Goal"
        local eventSide = scoringSide

        -- goalsTotal updates -62ms before goalFlag, so "N/A" means the goal was disallowed
        if scoringSide == "N/A" then
            playType = "No Goal"
            eventSide = scorerSide
        end

        -- Append (OG) only when a valid goal was scored by the conceding side
        if playType == "Goal" and scorerSide ~= "N/A" and scoringSide ~= scorerSide and scorerName ~= "Unknown" then
            scorerName = scorerName .. " (OG)"
        end

        return true, eventSide, scorerId, scorerName, playType
    end

    return false, "N/A", -1, "Unknown", "N/A"
end

---Checks if the replay save menu opened after a goal (`pes6.exe+3662EEF` == 1).
---@param reader MatchMemoryReader
---@return boolean
function MatchEventDetector:checkReplaySaveMenuOpened(reader)
    local state = reader:getStateReader()
    if not state or state.inMatch ~= 1 then
        self.replayLogged = false
        self.awaitingGoalReplay = false
        return false
    end

    if not self.awaitingGoalReplay then
        return false
    end

    ---@diagnostic disable-next-line: undefined-global
    local replayFlag = readByte("pes6.exe+3662EEF") or 0
    if replayFlag == 0 then
        self.replayLogged = false
        return false
    end

    if replayFlag == 1 and not self.replayLogged then
        self.replayLogged = true
        ClipLogger.pes6("Replay save menu opened (pes6.exe+3662EEF = 1).")
        return true
    end

    return false
end

return MatchEventDetector

end)()

local MatchMemoryReader = (function()
---@diagnostic disable: duplicate-doc-field

local ClipLogger = ClipLogger
local ClipConfig = ClipConfig
local RecordingSync = RecordingSync
local MatchEventDetector = MatchEventDetector

---@class MatchMemoryReader
---@field matchApi GameData|nil
---@field console Console|nil
---@field dataLoaded boolean
---@field lastLoggedPhase string|nil
---@field lastLoggedActive boolean|nil
---@field stoppageStartTick integer|nil
local MatchMemoryReader = {
    matchApi = nil,
    console = nil,
    dataLoaded = false,
    lastLoggedPhase = nil,
    lastLoggedActive = nil,
    stoppageAccumulatedMs = 0,
    lastStoppageTick = nil,
    stoppageLogged = false
}

local PLAY_TYPES = {
    [0] = "Open Play",
    [1] = "Free Kick",
    [2] = "Throw-In",
    [3] = "Corner Kick",
    [4] = "Penalty Kick",
    [5] = "Offside Free Kick",
    [6] = "Goal Kick",
    [7] = "Kick-Off"
}

function MatchMemoryReader:init(matchApi, console)
    self.matchApi = matchApi
    self.console = console
    self.dataLoaded = false
end

function MatchMemoryReader:getTimestampMs()
    return RecordingSync:getTimestampMs()
end

function MatchMemoryReader:getRecordingTime()
    return RecordingSync:getRecordingTime()
end

function MatchMemoryReader:getStateReader()
    return self.matchApi and self.matchApi.matchStateReader or nil
end

function MatchMemoryReader:ensureDataLoaded()
    if not self.matchApi or self.dataLoaded then return end
    local state = self:getStateReader()
    if state and state.inMatch == 1 then
        self.matchApi:updateData()
        self.dataLoaded = true
    end
end

function MatchMemoryReader:readTeamName(teamSide)
    if not self.matchApi or not teamSide or teamSide == "N/A" then return "Unknown" end
    self:ensureDataLoaded()
    local teams = self.matchApi.matchTeams
    local team = teams and teams[string.lower(teamSide)]
    return (team and team.name and team.name ~= "") and team.name or "Unknown"
end

function MatchMemoryReader:readPlayerId(teamSide, playerSlot)
    if not self.matchApi or not teamSide or teamSide == "N/A" or playerSlot < 0 then return -1 end
    self:ensureDataLoaded()
    self.matchApi.matchTeams:setData()
    local team = self.matchApi.matchTeams[string.lower(teamSide)]
    local playerId = team.startingLineup[playerSlot]
    return playerId or -1
end

function MatchMemoryReader:readPlayerName(teamSide, playerId)
    if not self.matchApi or not teamSide or teamSide == "N/A" or playerId < 0 then return "Unknown" end
    self:ensureDataLoaded()
    local player = self.matchApi.matchPlayers:findPlayer(string.lower(teamSide), playerId)
    return (player and player.name) or "Unknown"
end

---@return boolean isGoal, string teamSide, integer playerId, string playerName, string playType
function MatchMemoryReader:checkGoalScored()
    local isGoal, teamSide, playerId, playerName, playType = MatchEventDetector:checkGoalScored(self)
    return isGoal, teamSide, playerId, playerName, playType
end


function MatchMemoryReader:checkReplaySaveMenuOpened()
    return MatchEventDetector:checkReplaySaveMenuOpened(self)
end

function MatchMemoryReader:updateAndCheckActive()
    RecordingSync:pollObs()

    local state = self:getStateReader()
    if not state then return false end

    if type(state.setData) == "function" then
        state:setData()
    elseif type(state.updateData) == "function" then
        state:updateData()
    else
        return false
    end

    if state.inMatch == 0 then self.dataLoaded = false end

    local isStoppage = (state.matchTimer == 0 and state.engineClockState == 1 and state.inMatch == 1)
    local isCurrentlyActive = state.isMatchActive or isStoppage
    local cfg = ClipConfig.data

    if state.phase ~= self.lastLoggedPhase then
        self.lastLoggedPhase = state.phase
        if cfg.logPhaseChanges then
            ClipLogger.pes6(string.format("Phase -> %s (Period: %s, Timer: %s)", tostring(state.phase),
                tostring(state.periodIndicator), tostring(state.matchTimer)))
        end
    end

    if isCurrentlyActive ~= self.lastLoggedActive then
        self.lastLoggedActive = isCurrentlyActive
        if cfg.logGameplayActive then
            ClipLogger.pes6(string.format("Gameplay active -> %s (Clock: %s, Interval: %s)", tostring(isCurrentlyActive),
                tostring(state.engineClockState), tostring(state.isInterval)))
        end
    end

    if isStoppage then
        ---@diagnostic disable-next-line: undefined-global
        local now = getTickCount()
        if not self.stoppageLogged then
            self.stoppageLogged = true
            if cfg.logStoppageTime then
                ClipLogger.pes6("Stoppage time started (Timer hit 0).")
            end
        end

        if self.lastStoppageTick then
            self.stoppageAccumulatedMs = self.stoppageAccumulatedMs + (now - self.lastStoppageTick)
        end
        self.lastStoppageTick = now
    else
        -- Clock is paused (engineClockState == 0): freeze accumulation without resetting total
        self.lastStoppageTick = nil

        -- Reset completely only when a new period starts (matchTimer > 0) or outside match
        if (state.matchTimer and state.matchTimer > 0) or state.inMatch == 0 then
            self.stoppageAccumulatedMs = 0
            self.stoppageLogged = false
        end
    end

    return isCurrentlyActive
end

---Reads current ball possession byte from `pes6.exe+C18CF4`.
---Bit 5 (0x20 / 32): 0 = Home, 1 = Away.
---@return integer rawPoss, string teamSide, integer playerSlot
function MatchMemoryReader:readPossession()
    ---@diagnostic disable-next-line: undefined-global
    local rawPoss = readByte("pes6.exe+C18CF4") or 0xFF
    if rawPoss == 0xFF then
        return 0xFF, "N/A", -1
    end

    if rawPoss >= 0x20 then
        return rawPoss, "Away", rawPoss - 0x20
    end

    return rawPoss, "Home", rawPoss
end

---Reads current play type string and raw byte from `pes6.exe+37E0AA4`.
---@return string playType, integer rawPlayType
function MatchMemoryReader:readPlayType()
    ---@diagnostic disable-next-line: undefined-global
    local rawPlayType = readByte("pes6.exe+37E0AA4") or 0
    return PLAY_TYPES[rawPlayType] or "Unknown", rawPlayType
end

---Reads formatted match clock ("MM:SS" or "MM:00+MM:SS") and match period label.
---@return string matchTime, string matchPeriod
function MatchMemoryReader:readMatchClockAndPeriod()
    local state = self:getStateReader()
    if not state then return "00:00", "Unknown" end

    local periodMap = {
        [0] = "1st Half",
        [1] = "2nd Half",
        [2] = "Extra Time 1st Half",
        [3] = "Extra Time 2nd Half",
        [4] = "Penalties"
    }
    local periodLabel = periodMap[state.periodIndicator] or "Unknown"

    if state.matchTimer == 0 and state.engineClockState == 1 and state.inMatch == 1 then
        local baseMins = (state.periodIndicator == 0 and 45)
            or (state.periodIndicator == 1 and 90)
            or (state.periodIndicator == 2 and 105)
            or (state.periodIndicator == 3 and 120)
            or 45

        local realElapsedSec = (self.stoppageAccumulatedMs or 0) / 1000.0
        local scale = (state.timeScaleFactor and state.timeScaleFactor > 0) and state.timeScaleFactor or 3.0
        local extraSec = math.floor(realElapsedSec * scale)

        return string.format("%02d:00+%02d:%02d", baseMins, math.floor(extraSec / 60), extraSec % 60), periodLabel
    end

    local halfBaseSec = (state.periodIndicator == 2 or state.periodIndicator == 3) and 900 or 2700
    local halfSecElapsed = math.max(0, halfBaseSec - math.floor((state.matchTimer or 0) / 20))
    local periodOffset = (state.periodIndicator == 1 and 2700)
        or (state.periodIndicator == 2 and 5400)
        or (state.periodIndicator == 3 and 6300)
        or 0

    local totalSec = periodOffset + halfSecElapsed
    return string.format("%02d:%02d", math.floor(totalSec / 60), totalSec % 60), periodLabel
end

return MatchMemoryReader

end)()

local AutoClipperCommands = (function()
---@diagnostic disable: duplicate-doc-alias

local ClipMetadata = ClipMetadata
local ClipConfigStorage = ClipConfigStorage
local ClipFileHelper = ClipFileHelper
local ClipConfig = ClipConfig
local ClipBuilder = ClipBuilder
local RecordingSync = RecordingSync

---@alias CommandContext { console: Console, commands: ConsoleCommands }

local AutoClipperCommands = {}

---Starts, stops, or toggles recording sync (00:00.000).
AutoClipperCommands.rec = {
    usage = "/rec [start | stop]",
    desc = "Starts, stops, or toggles recording sync time.",
    ---@param ctx CommandContext
    ---@param action? string
    handler = function(ctx, action)
        local mode = (type(action) == "string") and string.lower(action:match("^%s*(.-)%s*$")) or ""

        if mode == "start" then
            if RecordingSync.isRecording then
                ctx.console.system("Recording sync is already active.", "rec")
            else
                RecordingSync:start()
            end
        elseif mode == "stop" then
            if not RecordingSync.isRecording then
                ctx.console.system("Recording sync is already stopped.", "rec")
            else
                RecordingSync:stop()
            end
        else
            if RecordingSync.isRecording then
                RecordingSync:stop()
            else
                RecordingSync:start()
            end
        end
    end
}

---Previews the goal clips that would be generated from the current match history.
AutoClipperCommands.preview = {
    usage = "/preview",
    desc = "Lists detected goal clips and their calculated timestamps.",
    ---@param ctx CommandContext
    handler = function(ctx)
        local segments = ClipBuilder:buildGoalClips(ClipMetadata.history, ClipConfig.data)
        if #segments == 0 then
            ctx.console.system("No goal clips found in current history (" .. #ClipMetadata.history .. " total events).",
                "preview")
            return
        end

        ctx.console.system(string.format("Found %d goal clip(s):", #segments), "preview")
        for idx, seg in ipairs(segments) do
            ctx.console.system(string.format("  [%d] %.3fs -> %.3fs | %s", idx, seg.startSec, seg.endSec, seg.label))
        end
    end
}

---Exports detected goal clips to a LosslessCut CSV file.
AutoClipperCommands.export = {
    usage = "/export [filename]",
    desc = "Exports goal clips to a LosslessCut-compatible CSV file.",
    ---@param ctx CommandContext
    ---@param customName? string
    handler = function(ctx, customName)
        if customName and customName ~= "" then
            local cleanName = customName:match("^%s*(.-)%s*$")
            if not cleanName:match("%.csv$") then
                cleanName = cleanName .. ".csv"
            end
            ClipConfig:update({ fileName = cleanName })
        end

        local ok, result, count = ClipBuilder:exportCsv(ClipMetadata.history, ClipConfig)
        if ok then
            ctx.console.system(string.format("Exported %d clip(s) to: %s", count, result), "export")
        else
            ctx.console.error(result)
        end
    end
}

---Views or modifies ClipConfig settings (padding, prior touches, output folder, etc.).
AutoClipperCommands.config = {
    usage = "/config [key] [value]",
    desc = "Views current clip settings or updates a specific setting.",
    ---@param ctx CommandContext
    ---@param key? string
    ---@param ... string
    handler = function(ctx, key, ...)
        local rawArg = (type(key) == "string") and key:match("^%s*(.-)%s*$") or ""
        local parsedKey = rawArg

        local extraArgs = {}
        for i = 1, select("#", ...) do
            local part = select(i, ...)
            if part ~= nil and tostring(part) ~= "" then
                table.insert(extraArgs, tostring(part))
            end
        end
        local parsedValStr = table.concat(extraArgs, " "):match("^%s*(.-)%s*$") or ""

        -- If ConsoleCommands passed everything in one string (e.g. "preferredTeam Real Madrid"), split it here
        if parsedValStr == "" and rawArg:find("%s+") then
            local k, v = rawArg:match("^(%S+)%s+(.+)$")
            if k and v then
                parsedKey = k
                parsedValStr = v:match("^%s*(.-)%s*$") or ""
            end
        end

        if parsedKey == "" then
            ctx.console.system("Current ClipConfig:", "config")
            for k, v in pairs(ClipConfig.data) do
                ctx.console.system(string.format("  %s = %s", tostring(k), tostring(v)))
            end
            return
        end

        if ClipConfig.data[parsedKey] == nil then
            ctx.console.error("Unknown config key: " .. parsedKey)
            return
        end

        if parsedValStr == "" then
            ctx.console.system(string.format("%s = %s", parsedKey, tostring(ClipConfig.data[parsedKey])), "config")
            return
        end

        -- Strip surrounding quotes so "" or "Real Madrid" store cleanly
        local unquoted = parsedValStr:match('^"(.*)"$') or parsedValStr:match("^'(.*)'$")
        if unquoted ~= nil then
            parsedValStr = unquoted:match("^%s*(.-)%s*$") or ""
        end

        -- Auto-cast value to match existing field type
        local currentType = type(ClipConfig.data[parsedKey])
        local finalValue = nil

        if currentType == "boolean" then
            finalValue = (string.lower(parsedValStr) == "true" or parsedValStr == "1")
        elseif currentType == "number" then
            finalValue = tonumber(parsedValStr)
        else
            finalValue = parsedValStr
        end

        if finalValue == nil then
            ctx.console.error(string.format("Invalid %s value for '%s': %s", currentType, parsedKey, parsedValStr))
            return
        end

        ClipConfig:update({ [parsedKey] = finalValue })
        local savedOk, saveMsg = ClipConfigStorage:save()
        if not savedOk then
            ctx.console.error(saveMsg)
        end

        ctx.console.system(string.format("Updated %s = %s", parsedKey, tostring(ClipConfig.data[parsedKey])), "config")
    end
}

---Clears the recorded event history.
AutoClipperCommands.clearhistory = {
    usage = "/clearhistory",
    desc = "Clears all recorded match events from ClipMetadata history.",
    ---@param ctx CommandContext
    handler = function(ctx)
        local count = #ClipMetadata.history
        ClipMetadata:clear()
        ctx.console.system(string.format("Cleared %d event(s) from history.", count), "clearhistory")
    end
}

---Saves the raw ClipMetadata.history to a reusable Lua file for offline testing.
AutoClipperCommands.savehistory = {
    usage = "/savehistory [filename]",
    desc = "Exports the raw event history to a file for later replay/testing.",
    ---@param ctx CommandContext
    ---@param customName? string
    handler = function(ctx, customName)
        local dir = ClipConfig.data.outputDir:gsub("[\\/]+$", "")
        local name = (type(customName) == "string" and customName:match("^%s*(.-)%s*$") ~= "")
            and customName:match("^%s*(.-)%s*$")
            or "pes6_history_dump.lua"

        if not name:match("%.lua$") then
            name = name .. ".lua"
        end

        local fullPath = dir .. "\\" .. name
        local ok, res, count = ClipMetadata:exportHistory(fullPath)
        if ok then
            ctx.console.system(string.format("Saved %d event(s) to: %s", count, res), "savehistory")
        else
            ctx.console.error(res)
        end
    end
}

---Loads a saved ClipMetadata.history file so ClipBuilder can be tested offline.
AutoClipperCommands.loadhistory = {
    usage = "/loadhistory [filename]",
    desc = "Imports a saved event history file into memory.",
    ---@param ctx CommandContext
    ---@param customName? string
    handler = function(ctx, customName)
        local dir = ClipConfig.data.outputDir:gsub("[\\/]+$", "")
        local name = (type(customName) == "string" and customName:match("^%s*(.-)%s*$") ~= "")
            and customName:match("^%s*(.-)%s*$")
            or "pes6_history_dump.lua"

        if not name:match("%.lua$") then
            name = name .. ".lua"
        end

        local fullPath = dir .. "\\" .. name
        local ok, res, count = ClipMetadata:importHistory(fullPath)
        if ok then
            ctx.console.system(string.format("Loaded %d event(s) from: %s", count, res), "loadhistory")
        else
            ctx.console.error(res)
        end
    end
}

---Adds extra pre/post padding seconds directly to a specific clip row in the exported CSV file.
AutoClipperCommands.padclip = {
    usage = "/padclip <goalIndex> <extraPreSec> [extraPostSec] [filename]",
    desc = "Adjusts pre/post seconds for a specific clip in the last exported CSV without altering history.",
    ---@param ctx CommandContext
    ---@param ... string
    handler = function(ctx, ...)
        local tokens = {}
        for i = 1, select("#", ...) do
            local arg = select(i, ...)
            if type(arg) == "string" then
                for word in arg:gmatch("%S+") do
                    table.insert(tokens, word)
                end
            end
        end

        local targetRow = tonumber(tokens[1])
        local extraPre = tonumber(tokens[2])
        local extraPost = tonumber(tokens[3]) or 0
        local customFile = (#tokens >= 4) and table.concat(tokens, " ", 4) or ""
        customFile = customFile:match('^"(.*)"$') or customFile:match("^'(.*)'$") or customFile

        if not targetRow or not extraPre then
            ctx.console.error("Usage: /padclip <goalIndex> <extraPreSec> [extraPostSec] [filename]")
            return
        end

        local csvPath
        if customFile ~= "" then
            local name = customFile:match("%.csv$") and customFile or (customFile .. ".csv")
            csvPath = ClipFileHelper:buildFullPath(name)
        else
            csvPath = (ClipConfig.lastExportedPath and ClipConfig.lastExportedPath ~= "")
                and ClipConfig.lastExportedPath
                or ClipFileHelper:buildFullPath()
        end

        local file = io.open(csvPath, "r")
        if not file then
            ctx.console.error("CSV file not found: " .. csvPath .. " (run /export first)")
            return
        end

        local lines = {}
        for line in file:lines() do
            table.insert(lines, line)
        end
        file:close()

        local rowIdx = math.floor(targetRow)
        if not lines[rowIdx] then
            ctx.console.error(string.format("Goal #%d not found in CSV (total clips: %d).", rowIdx, #lines))
            return
        end

        local startStr, endStr, label = lines[rowIdx]:match("^([%d%.]+),([%d%.]+),(.*)$")
        local startSec, endSec = tonumber(startStr), tonumber(endStr)
        if not startSec or not endSec then
            ctx.console.error("Invalid CSV format on line " .. rowIdx)
            return
        end

        local newStart = math.max(0.0, startSec - extraPre)
        local newEnd = math.max(newStart + 0.5, endSec + extraPost)
        lines[rowIdx] = string.format("%.3f,%.3f,%s", newStart, newEnd, label)

        local outFile, err = io.open(csvPath, "w")
        if not outFile then
            ctx.console.error("Failed to write CSV: " .. tostring(err))
            return
        end
        outFile:write(table.concat(lines, "\n") .. "\n")
        outFile:close()

        ctx.console.system(
            string.format("Padded clip #%d in %s: %.3fs -> %.3fs", rowIdx, csvPath, newStart, newEnd),
            "padclip"
        )
    end
}

return AutoClipperCommands

end)()

local AutoClipperEvents = (function()
local LEF = require("lua-engine-form")
local ExternalProcessReader = ExternalProcessReader
local ClipLogger = ClipLogger
local ClipConfigStorage = ClipConfigStorage
local ClipMetadata = ClipMetadata
local MatchMemoryReader = MatchMemoryReader
local AutoClipperCommands = AutoClipperCommands

local AutoClipperEvents = {}

--- Lifecycle hook invoked automatically during Creator:init() right after the form is built and defaults are applied.
---@param fm FormManager
function AutoClipperEvents:onReady(fm)
    ClipLogger.init(fm.states.console)
    ClipConfigStorage:init("config.lua")
    ClipConfigStorage:load()
    MatchMemoryReader:init(fm.states.gameApi, fm.states.console)
end

---Exposes the AutoClipper console commands table as a public FormManager action.
---@param fm FormManager
---@return table
function AutoClipperEvents:getCommands(fm)
    return AutoClipperCommands
end

---Watches OBS Studio process connection (1000ms timer). Enables PES 6 watcher only when OBS is ready.
---@param fm FormManager
---@diagnostic disable-next-line: undefined-doc-name
---@param sender CETimer
function AutoClipperEvents:onTmrObsWatcherTimer(fm, sender)
    local isObsReady = ExternalProcessReader:isProcessReady("obs64.exe", "obs64.exe")

    if isObsReady ~= fm.states.obsConnected then
        fm.states.obsConnected = isObsReady

        if isObsReady then
            ClipLogger.obs("OBS Studio connected. Starting PES 6 process watcher...")
            if fm.components.tmrPesWatcher then
                fm.components.tmrPesWatcher.Enabled = true
            end
        else
            ClipLogger.error("OBS Studio is not running. Waiting for obs64.exe before attaching to PES 6.")
            fm.states.pesConnected = false
            if fm.components.tmrPesWatcher then
                fm.components.tmrPesWatcher.Enabled = false
            end
            if fm.components.tmrMemoryReader then
                fm.components.tmrMemoryReader.Enabled = false
            end
        end
    end
end

---Watches PES 6 process connection (1000ms timer). Runs only after OBS Studio is confirmed active.
---@param fm FormManager
---@diagnostic disable-next-line: undefined-doc-name
---@param sender CETimer
function AutoClipperEvents:onTmrPesWatcherTimer(fm, sender)
    if not fm.states.obsConnected then
        sender.Enabled = false
        return
    end

    ---@diagnostic disable-next-line: undefined-global
    local pesPid = getProcessIDFromProcessName("pes6.exe") or 0
    local isPesReady = (pesPid > 0)

    if pesPid > 0 and getOpenedProcessID() ~= pesPid then
        ---@diagnostic disable-next-line: undefined-global
        openProcess(pesPid)
    end

    if isPesReady ~= fm.states.pesConnected then
        fm.states.pesConnected = isPesReady

        if isPesReady then
            ClipLogger.pes6("PES 6 attached successfully. Match memory reader is now active.")
        else
            ClipLogger.error("PES 6 process not found. Waiting for pes6.exe...")
        end
    end

    if fm.components.tmrMemoryReader then
        fm.components.tmrMemoryReader.Enabled = isPesReady
    end
end

---@param fm FormManager
---@diagnostic disable-next-line: undefined-doc-name
---@param sender CETimer
function AutoClipperEvents:onTmrMemoryReaderTimer(fm, sender)
    local isGoal, goalSide, goalSlot, goalScorer, goalPlayType = MatchMemoryReader:checkGoalScored()
    if isGoal then
        local matchTime, matchPeriod = MatchMemoryReader:readMatchClockAndPeriod()
        local recTime, recSec = MatchMemoryReader:getRecordingTime()

        ClipMetadata:push({
            teamSide = goalSide,
            teamName = MatchMemoryReader:readTeamName(goalSide),
            playerSlot = goalSlot,
            playerName = goalScorer,
            playType = goalPlayType or "Goal",
            timestamp = MatchMemoryReader:getTimestampMs(),
            matchTime = matchTime,
            matchPeriod = matchPeriod,
            recordingTime = recTime,
            recordingSec = recSec
        })

        ClipLogger.goal(ClipMetadata:format())
    end

    -- 1.5. Check for replay save menu opened (triggers even while match clock is paused)
    if MatchMemoryReader:checkReplaySaveMenuOpened() then
        local matchTime, matchPeriod = MatchMemoryReader:readMatchClockAndPeriod()
        local recTime, recSec = MatchMemoryReader:getRecordingTime()

        ClipMetadata:push({
            teamSide = "N/A",
            teamName = "Unknown",
            playerSlot = -1,
            playerName = "Replay",
            playType = "Replay",
            timestamp = MatchMemoryReader:getTimestampMs(),
            matchTime = matchTime,
            matchPeriod = matchPeriod,
            recordingTime = recTime,
            recordingSec = recSec
        })

        ClipLogger.possession(ClipMetadata:format())
    end

    -- 2. Verify active gameplay
    if not MatchMemoryReader:updateAndCheckActive() then
        return
    end

    local rawValue, teamSide, playerSlot = MatchMemoryReader:readPossession()
    local playType, rawPlayType = MatchMemoryReader:readPlayType()
    fm.states.lastEventKey = fm.states.lastEventKey or ""

    -- Case A: Ball is stopped in a set piece (0xFF) -> Store pending set-piece silently
    if rawValue == 0xFF then
        if (rawPlayType or 0) > 0 then
            ---@diagnostic disable-next-line: undefined-global
            local isGoalCelebration = (readByte("pes6.exe+3689F39") or 0) == 1
            if not (isGoalCelebration and rawPlayType == 7) then
                fm.states.pendingSetPiece = playType
            end
        end
        return
    end

    -- Ignore any touch while rawPlayType is still > 0 (e.g., the foul contact before the camera cut)
    if (rawPlayType or 0) > 0 then
        return
    end

    -- Case B1: Set-piece execution (triggers ONLY once the ball is back in play and rawPlayType == 0)
    if fm.states.pendingSetPiece then
        local spType = fm.states.pendingSetPiece
        fm.states.pendingSetPiece = nil
        fm.states.lastEventKey = string.format("EXEC_%d_%s", rawValue, spType)

        local matchTime, matchPeriod = MatchMemoryReader:readMatchClockAndPeriod()
        local recTime, recSec = MatchMemoryReader:getRecordingTime()

        ClipMetadata:push({
            teamSide = teamSide,
            teamName = MatchMemoryReader:readTeamName(teamSide),
            playerSlot = playerSlot,
            playerName = MatchMemoryReader:readPlayerName(teamSide, playerSlot),
            playType = spType,
            timestamp = MatchMemoryReader:getTimestampMs(),
            matchTime = matchTime,
            matchPeriod = matchPeriod,
            recordingTime = recTime,
            recordingSec = recSec
        })

        ClipLogger.possession(ClipMetadata:format())
        return
    end

    -- Case B2: Normal Open Play possession
    local eventKey = string.format("PLAY_%d_0", rawValue)
    if eventKey ~= fm.states.lastEventKey then
        fm.states.lastEventKey = eventKey

        local matchTime, matchPeriod = MatchMemoryReader:readMatchClockAndPeriod()
        local recTime, recSec = MatchMemoryReader:getRecordingTime()

        ClipMetadata:push({
            teamSide = teamSide,
            teamName = MatchMemoryReader:readTeamName(teamSide),
            playerSlot = playerSlot,
            playerName = MatchMemoryReader:readPlayerName(teamSide, playerSlot),
            playType = "Open Play",
            timestamp = MatchMemoryReader:getTimestampMs(),
            matchTime = matchTime,
            matchPeriod = matchPeriod,
            recordingTime = recTime,
            recordingSec = recSec
        })

        ClipLogger.possession(ClipMetadata:format())
    end
end

return AutoClipperEvents

end)()

local AutoClipperCreator = (function()
local LEF = require("lua-engine-form")
local AutoClipperEvents = AutoClipperEvents

---@class AutoClipperCreator : FormCreator
local AutoClipperCreator = setmetatable({}, { __index = LEF.FormCreator })
AutoClipperCreator.__index = AutoClipperCreator

function AutoClipperCreator:config()
    return {
        -- parent = "frmMain",
        -- container = "pnlWorkspace"
    }
end

function AutoClipperCreator:defaults()
    return {
        -- Component default properties (e.g., lblStatus = { Caption = "Ready" })
    }
end

function AutoClipperCreator:build()
    ---@diagnostic disable-next-line: undefined-global
    local frmAutoClipper = createForm(false)
    frmAutoClipper.Name = "frmAutoClipper"
    frmAutoClipper.Caption = "AutoClipper"
    frmAutoClipper.Width = 520
    frmAutoClipper.Height = 310
    frmAutoClipper.Position = poScreenCenter

    ---@diagnostic disable-next-line: undefined-global
    local pnlContainer = createPanel(frmAutoClipper)
    pnlContainer.Name = "pnlContainer"
    pnlContainer.Parent = frmAutoClipper
    pnlContainer.Align = alClient
    pnlContainer.BevelOuter = "bvNone"
    pnlContainer.Caption = ""

    ---@diagnostic disable-next-line: undefined-global
    local tmrObsWatcher = createTimer(frmAutoClipper, true)
    tmrObsWatcher.Name = "tmrObsWatcher"
    tmrObsWatcher.Interval = 1000

    ---@diagnostic disable-next-line: undefined-global
    local tmrPesWatcher = createTimer(frmAutoClipper, false)
    tmrPesWatcher.Name = "tmrPesWatcher"
    tmrPesWatcher.Interval = 1000

    ---@diagnostic disable-next-line: undefined-global
    local tmrMemoryReader = createTimer(frmAutoClipper, false)
    tmrMemoryReader.Name = "tmrMemoryReader"
    tmrMemoryReader.Interval = 100

    return frmAutoClipper
end

function AutoClipperCreator:events()
    return AutoClipperEvents
end

return AutoClipperCreator

end)()

---@type { Names: pes6_auto_clipperNames, AutoClipperCreator: FormCreator<pes6_auto_clipper_AutoClipperActions> }
return {
    Names = {
        AutoClipper = "frmAutoClipper"
    },
    AutoClipperCreator = AutoClipperCreator
}
