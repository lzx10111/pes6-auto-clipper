---@diagnostic disable: duplicate-doc-alias

local ClipMetadata = require("ClipMetadata")
local ClipConfigStorage = require("ClipConfigStorage")
local ClipFileHelper = require("ClipFileHelper")
local ClipConfig = require("ClipConfig")
local ClipBuilder = require("ClipBuilder")
local RecordingSync = require("RecordingSync")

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
