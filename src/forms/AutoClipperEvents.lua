local LEF = require("lua-engine-form")
local ExternalProcessReader = require("ExternalProcessReader")
local ClipLogger = require("ClipLogger")
local ClipConfigStorage = require("ClipConfigStorage")
local ClipMetadata = require("ClipMetadata")
local MatchMemoryReader = require("MatchMemoryReader")
local AutoClipperCommands = require("AutoClipperCommands")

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
