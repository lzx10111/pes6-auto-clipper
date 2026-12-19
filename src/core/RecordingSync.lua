---@diagnostic disable: duplicate-doc-field

local ExternalProcessReader = require("ExternalProcessReader")
local ClipConfig = require("ClipConfig")
local ClipMetadata = require("ClipMetadata")
local ClipBuilder = require("ClipBuilder")
local ClipFileHelper = require("ClipFileHelper")
local ClipLogger = require("ClipLogger")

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