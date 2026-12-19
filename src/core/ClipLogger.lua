---@diagnostic disable: duplicate-doc-field

local ClipConfig = require("ClipConfig")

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