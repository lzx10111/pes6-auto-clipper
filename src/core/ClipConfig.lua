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