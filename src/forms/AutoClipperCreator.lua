local LEF = require("lua-engine-form")
local AutoClipperEvents = require("AutoClipperEvents")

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
