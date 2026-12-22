---@diagnostic disable: duplicate-doc-field

local ClipLogger = require("ClipLogger")
local ClipConfig = require("ClipConfig")
local RecordingSync = require("RecordingSync")
local MatchEventDetector = require("MatchEventDetector")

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
