local ClipConfig = require("ClipConfig")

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