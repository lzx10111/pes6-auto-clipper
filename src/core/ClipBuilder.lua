---@diagnostic disable: duplicate-doc-field

local ClipFileHelper = require("ClipFileHelper")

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
