---@diagnostic disable: duplicate-doc-field

local ClipLogger = require("ClipLogger")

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
