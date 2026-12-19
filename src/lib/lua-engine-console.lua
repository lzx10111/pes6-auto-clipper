-- =========================================================================
-- forms (Portable Component Bundle for lua-engine-form)
-- =========================================================================

---@class lua_engine_consoleNames
---@field Console string # Target form Name: "frmConsole"

---@class lua_engine_console_ConsoleActions
---@field getConsole fun(self: lua_engine_console_ConsoleActions): Console Returns the Console controller API bound to this form.
---@field getCommands fun(self: lua_engine_console_ConsoleActions): ConsoleCommands Returns the ConsoleCommands registry API to register or query commands.
---@field refreshCommands fun(self: lua_engine_console_ConsoleActions): any Reloads the commands ComboBox with all currently registered commands.

---@diagnostic disable: duplicate-set-field, duplicate-doc-field

local Console = (function()
---@diagnostic disable: duplicate-doc-field, duplicate-set-field

---@class Console
---@field lstConsole any
---@field history string[]
---@field colors integer[]
---@field init fun(lstComponent: any)
---@field log fun(message: string)
---@field system fun(message: string, command?: string)
---@field error fun(message: string)
---@field match fun(message: string)
---@field data fun(message: string)
---@field getHistory fun(): string[]
---@field clear fun()
local Console = {
    lstConsole = nil,
    history = {},
    colors = {}
}

local emergencyLimit = 500

function Console.init(lstComponent)
    Console.lstConsole = lstComponent
    Console.history = {}
    Console.colors = {}

    if Console.lstConsole then
        Console.lstConsole.Style = 'lbOwnerDrawFixed'
        Console.lstConsole.ItemHeight = 18

        Console.lstConsole.OnDrawItem = function(sender, index, rect, state)
            local canvas = sender.Canvas

            canvas.Brush.Color = sender.Color or 0xFFFFFF
            canvas.fillRect(rect)

            if Console.colors and index < #Console.colors then
                local color = Console.colors[index + 1] or 0x000000
                canvas.Font.Color = color
            else
                canvas.Font.Color = 0x000000
            end

            if index < sender.Items.Count then
                local text = sender.Items.getString(index)
                canvas.textOut(rect.Left + 4, rect.Top + 2, text)
            end
        end
    end
end

local function writeToConsole(message, colorCode)
    table.insert(Console.history, message)

    if Console.lstConsole then
        if Console.lstConsole.Items.Count >= emergencyLimit then
            Console.clear()
            writeToConsole("[SYSTEM] Console auto-cleared due to emergency limit.", 0x0080FF)
        end

        Console.lstConsole.Items.add(message)
        table.insert(Console.colors, colorCode or 0x000000)

        local textWidth = Console.lstConsole.Canvas.getTextWidth(message) + 20
        if textWidth > (Console.lstConsole.ScrollWidth or 0) then
            Console.lstConsole.ScrollWidth = textWidth
        end

        Console.lstConsole.ItemIndex = Console.lstConsole.Items.Count - 1
    else
        print("[Console Error] ListBox not assigned: " .. tostring(message))
    end
end

--- Appends a custom-tagged message highlighted with a specific BGR color code.
---@param tag string Tag label (automatically uppercased inside brackets, e.g. "pes6" -> "[PES6]")
---@param message string Message text
---@param colorCode? integer BGR hex color code (defaults to black 0x000000)
function Console.custom(tag, message, colorCode)
    local cleanTag = string.upper(tostring(tag or "INFO"))
    writeToConsole(string.format("[%s] %s", cleanTag, tostring(message)), colorCode or 0x000000)
end

--- Appends a standard log message to the console.
---@param message string
function Console.log(message)
    Console.custom("LOG", message, 0x000000)
end

--- Appends a system message, optionally prefixed by the executed command.
---@param message string
---@param command? string
function Console.system(message, command)
    if command then
        message = command .. " -> " .. message
    end
    Console.custom("SYSTEM", message, 0x666666)
end

--- Appends an error message highlighted in red.
---@param message string
function Console.error(message)
    Console.custom("ERROR", message, 0x0000FF)
end

--- Appends a data inspection entry highlighted in dark green.
---@param message string
function Console.data(message)
    Console.custom("DATA", message, 0x006400)
end

--- Returns the full history array of logged messages.
---@return string[]
function Console.getHistory()
    return Console.history
end

--- Clears all visible lines and color metadata from the console ListBox.
function Console.clear()
    Console.colors = {}
    if Console.lstConsole then
        Console.lstConsole.Items.clear()
        Console.lstConsole.ScrollWidth = 0
    end
end

return Console
end)()

local ConsoleCommands = (function()
---@diagnostic disable: duplicate-doc-field, duplicate-set-field

---@class ConsoleCommands
---@field console? Console
---@field state table<string, any>
---@field init fun(consoleInstance: Console)
---@field register fun(name: string, def: table|function)
---@field registerModule fun(category: string, moduleTable: table)
---@field getCommandList fun(): string[]
---@field getCommandInfo fun(cmdName: string): table|nil
---@field getState fun(key: string, default?: any): any
---@field execute fun(rawInput: string)
local ConsoleCommands = {
    console = nil,
    _registry = {},
    state = {}
}

--- Injects the active Console instance so commands can output messages without circular requires.
---@param consoleInstance Console
function ConsoleCommands.init(consoleInstance)
    ConsoleCommands.console = consoleInstance
end

function ConsoleCommands.register(name, def)
    name = name:lower():gsub("^/", "")
    ConsoleCommands._registry[name] = {
        handler  = type(def) == "table" and def.handler or def,
        desc     = type(def) == "table" and def.desc or "No description provided.",
        usage    = type(def) == "table" and def.usage or ("/" .. name),
        category = type(def) == "table" and def.category or "General"
    }
end

function ConsoleCommands.registerModule(category, moduleTable)
    for name, def in pairs(moduleTable) do
        if type(def) == "function" or type(def) == "table" then
            if type(def) == "table" then
                def.category = def.category or category
            end
            ConsoleCommands.register(name, def)
        end
    end
end

function ConsoleCommands.getCommandList()
    local commands = {}
    for cmdName, _ in pairs(ConsoleCommands._registry) do
        table.insert(commands, cmdName)
    end
    table.sort(commands)
    return commands
end

function ConsoleCommands.getCommandInfo(cmdName)
    return ConsoleCommands._registry[cmdName:lower():gsub("^/", "")]
end

function ConsoleCommands.getState(key, default)
    if ConsoleCommands.state[key] == nil and default ~= nil then
        ConsoleCommands.state[key] = default
    end
    return ConsoleCommands.state[key]
end

function ConsoleCommands.execute(rawInput)
    if not rawInput or rawInput == "" then return end

    local cmdName, arg = rawInput:match("^(%S+)%s*(.*)$")
    if not cmdName then return end

    cmdName = cmdName:lower():gsub("^/", "")
    local cmd = ConsoleCommands._registry[cmdName]

    if cmd and type(cmd.handler) == "function" then
        local ctx = {
            console = ConsoleCommands.console,
            commands = ConsoleCommands
        }
        cmd.handler(ctx, arg)
    elseif ConsoleCommands.console then
        ConsoleCommands.console.system("Invalid command: " .. cmdName .. " (type /help to see available commands)")
    end
end

return ConsoleCommands
end)()

local CoreCommands = (function()
local CoreCommands = {}

local function matchCommandName(target, validCommands, indexedCache)
    local numTarget = tonumber(target)
    if numTarget and indexedCache and indexedCache[numTarget] then
        return indexedCache[numTarget], nil
    end

    for _, cmd in ipairs(validCommands) do
        if cmd == target then return cmd, nil end
    end

    local lowerTarget = string.lower(target)
    local matches = {}
    for _, cmdName in ipairs(validCommands) do
        if string.sub(string.lower(cmdName), 1, #lowerTarget) == lowerTarget then
            table.insert(matches, cmdName)
        end
    end

    if #matches == 1 then
        return matches[1], nil
    elseif #matches > 1 then
        return nil, matches
    end

    return nil, nil
end

CoreCommands.help = {
    usage = "/help [index | command]",
    desc = "Lists all available commands or shows details for a specific one.",
    ---@param ctx { console: Console, commands: ConsoleCommands }
    ---@param target? string
    handler = function(ctx, target)
        local console = ctx.console
        local commands = ctx.commands
        local validCommands = commands.getCommandList()

        if not target or target == "" then
            commands.state.lastHelpCommands = validCommands
            console.system("Available commands (use /help <index | prefix> for details):", "help")
            for idx, cmdName in ipairs(validCommands) do
                local info = commands.getCommandInfo(cmdName)
                if info then
                    console.system(string.format("  [%d] /%s [%s]", idx, cmdName, info.category))
                end
            end
            return
        end

        target = target:gsub("^/", "")
        local lastHelp = commands.state.lastHelpCommands
        local matchedCmd, multipleMatches = matchCommandName(target, validCommands, lastHelp)

        if multipleMatches then
            console.system("Multiple commands match '" .. target .. "': /" .. table.concat(multipleMatches, ", /"), "help")
            return
        elseif not matchedCmd then
            console.error("Unknown command in help: " .. target)
            return
        end

        local info = commands.getCommandInfo(matchedCmd)
        if info then
            console.system(info.usage .. " -> " .. info.desc, matchedCmd)
        end
    end
}

CoreCommands.clear = {
    usage = "/clear",
    desc = "Clears the console output.",
    ---@param ctx { console: Console, commands: ConsoleCommands }
    handler = function(ctx)
        ctx.console.clear()
    end
}

CoreCommands.copy = {
    usage = "/copy [lines]",
    desc = "Copies the console history (or the last N lines) to the clipboard.",
    ---@param ctx { console: Console, commands: ConsoleCommands }
    ---@param countArg? string
    handler = function(ctx, countArg)
        local history = ctx.console.getHistory()

        if not history or #history == 0 then
            ctx.console.system("Console history is empty. Nothing copied.", "copy")
            return
        end

        local total = #history
        local limit = tonumber(countArg)
        local startIndex = 1

        if limit and limit > 0 and limit < total then
            startIndex = total - math.floor(limit) + 1
        end

        local slice = {}
        for i = startIndex, total do
            table.insert(slice, history[i])
        end

        local textToCopy = table.concat(slice, "\n")

        ---@diagnostic disable-next-line: undefined-global
        writeToClipboard(textToCopy)
        ctx.console.system(string.format("Copied %d line(s) to clipboard.", #slice), "copy")
    end
}

return CoreCommands
end)()

local JsonCommands = (function()
---@diagnostic disable: duplicate-doc-alias

---@alias CommandContext { console: Console, commands: ConsoleCommands }

local JsonCommands = {}

local function getPathString(currentPath)
    return (not currentPath or #currentPath == 0)
        and "root"
        or ("root." .. table.concat(currentPath, "."))
end

local function resolveNode(dataSource, currentPath, extraPath)
    local node = (type(dataSource) == "function") and dataSource() or dataSource
    if type(node) ~= "table" then return nil end

    for _, key in ipairs(currentPath or {}) do
        if type(node) == "table" then
            node = node[key] or node[tonumber(key)]
        else
            return nil
        end
    end

    if extraPath and extraPath ~= "" then
        for key in string.gmatch(extraPath, "[^%.]+") do
            if type(node) == "table" then
                node = node[key] or node[tonumber(key)]
            else
                return nil
            end
        end
    end

    return node
end

local function matchTableKey(tbl, target, indexedCache)
    if type(tbl) ~= "table" or target == nil then
        return nil, nil
    end

    local strTarget = tostring(target)
    local numTarget = tonumber(strTarget)
    if numTarget and indexedCache and indexedCache[numTarget] ~= nil then
        return indexedCache[numTarget], nil
    end

    if tbl[strTarget] ~= nil then
        return strTarget, nil
    end

    local lowerTarget = string.lower(strTarget)
    local matches = {}
    for k, _ in pairs(tbl) do
        local keyStr = tostring(k)
        if string.sub(string.lower(keyStr), 1, #lowerTarget) == lowerTarget then
            table.insert(matches, keyStr)
        end
    end

    table.sort(matches)
    if #matches == 1 then
        return matches[1], nil
    elseif #matches > 1 then
        return nil, matches
    end

    return nil, nil
end

---@param commands ConsoleCommands
local function getExplorerState(commands)
    return {
        path = commands.getState("currentPath", {}),
        lastKeys = commands.getState("lastLsKeys", {}),
        source = commands.getState("dataSource", {})
    }
end

JsonCommands.pwd = {
    usage = "/pwd",
    desc = "Prints the current path in the data tree.",
    ---@param ctx CommandContext
    handler = function(ctx)
        local st = getExplorerState(ctx.commands)
        ctx.console.system("Current path: " .. getPathString(st.path), "pwd")
    end
}

JsonCommands.ls = {
    usage = "/ls",
    desc = "Lists keys and values at the current path.",
    ---@param ctx CommandContext
    handler = function(ctx)
        local st = getExplorerState(ctx.commands)
        local node = resolveNode(st.source, st.path)

        if type(node) ~= "table" then
            ctx.console.system("Current node is a value: " .. tostring(node), "ls")
            return
        end

        local keys = {}
        for k, _ in pairs(node) do
            table.insert(keys, k)
        end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        ctx.commands.state.lastLsKeys = keys

        ctx.console.system("Contents of " .. getPathString(st.path) .. ":", "ls")
        for idx, k in ipairs(keys) do
            local v = node[k]
            local suffix = (type(v) == "table") and "/" or (" = " .. tostring(v))
            ctx.console.system(string.format("  [%d] %s%s", idx, tostring(k), suffix))
        end
    end
}

JsonCommands.cd = {
    usage = "/cd <key | index | .. | />",
    desc = "Navigates into a child node or parent directory.",
    ---@param ctx CommandContext
    ---@param target? string
    handler = function(ctx, target)
        target = (type(target) == "string") and target:match("^%s*(.-)%s*$") or ""
        local st = getExplorerState(ctx.commands)

        if target == "" or target == "/" or target == "root" then
            ctx.commands.state.currentPath = {}
            ctx.console.system("Moved to: " .. getPathString(ctx.commands.state.currentPath), "cd")
            JsonCommands.ls.handler(ctx)
            return
        end

        if target == ".." then
            if #st.path > 0 then table.remove(st.path) end
            ctx.console.system("Moved to: " .. getPathString(st.path), "cd")
            JsonCommands.ls.handler(ctx)
            return
        end

        local currentNode = resolveNode(st.source, st.path)
        if type(currentNode) ~= "table" then
            ctx.console.error("Current path is not a table.")
            return
        end

        local matchedKey, multipleMatches = matchTableKey(currentNode, target, st.lastKeys)

        if multipleMatches then
            ctx.console.system("Multiple matches: " .. table.concat(multipleMatches, ", "), "cd")
            return
        elseif matchedKey == nil then
            ctx.console.error("Path not found: " .. getPathString(st.path) .. "." .. target)
            return
        end

        table.insert(st.path, matchedKey)
        ctx.console.system("Moved to: " .. getPathString(st.path), "cd")
        JsonCommands.ls.handler(ctx)
    end
}

return JsonCommands
end)()

local ConsoleEvents = (function()
local LEF = require("lua-engine-form")
local Console = Console
local ConsoleCommands = ConsoleCommands

local ConsoleEvents = {}

--- Lifecycle hook invoked automatically during Creator:init() right after the form is built and defaults are applied.
---@param fm FormManager
function ConsoleEvents:onReady(fm)
    local lstComponent = fm.components.lstConsole
    Console.init(lstComponent)
    ConsoleCommands.init(Console)
    ConsoleCommands.registerModule("Console", CoreCommands)
    ConsoleCommands.registerModule("Json", JsonCommands)

    self:refreshCommands(fm)
end

--- Returns the Console controller API bound to this form.
---@param fm FormManager
---@return Console
function ConsoleEvents:getConsole(fm)
    return Console
end

--- Returns the ConsoleCommands registry API to register or query commands.
---@param fm FormManager
---@return ConsoleCommands
function ConsoleEvents:getCommands(fm)
    return ConsoleCommands
end

--- Reloads the commands ComboBox with all currently registered commands.
---@param fm FormManager
function ConsoleEvents:refreshCommands(fm)
    local cmb = fm.components.cmbCommands
    if not cmb then return end

    cmb.Items.clear()
    cmb.Items.add("--- Select Command ---")

    local commandList = ConsoleCommands.getCommandList()
    for _, cmdName in ipairs(commandList) do
        cmb.Items.add(cmdName)
    end

    cmb.setItemIndex(0)
end

---@param fm FormManager
---@param sender ComboBox
function ConsoleEvents:onCmbCommandsChange(fm, sender)
    local idx = fm.components.cmbCommands.getItemIndex()
    if idx > 0 then
        local cmd = fm.components.cmbCommands.getItems().getString(idx)
        fm.components.edtCommandInput.Text = cmd
        fm.components.edtCommandInput.setFocus()
    end
end

---@param fm FormManager
---@param sender Edit
---@param key string
function ConsoleEvents:onEdtCommandInputKeyPress(fm, sender, key)
    if string.byte(key) == 13 then
        local inputCmd = fm.components.edtCommandInput.Text

        if string.sub(inputCmd, 1, 1) == "/" then
            inputCmd = string.sub(inputCmd, 2)
        end

        ConsoleCommands.execute(inputCmd)

        fm.components.edtCommandInput.Text = ""
        fm.components.cmbCommands.setItemIndex(0)
        return nil
    end

    return key
end

---@param fm FormManager
function ConsoleEvents.addCmbCommandsItems(fm)
    if fm.components.cmbCommands then
        fm.components.cmbCommands.Items.clear()
        fm.components.cmbCommands.Items.add("--- Select Command ---")

        local commandList = ConsoleCommands.getCommandList()
        for _, cmdName in ipairs(commandList) do
            fm.components.cmbCommands.Items.add(cmdName)
        end

        fm.components.cmbCommands.setItemIndex(0)
    end
end

return ConsoleEvents

end)()

local ConsoleCreator = (function()
local LEF = require("lua-engine-form")
local ConsoleEvents = ConsoleEvents

---@class ConsoleCreator : FormCreator
local ConsoleCreator = setmetatable({}, { __index = LEF.FormCreator })
ConsoleCreator.__index = ConsoleCreator

function ConsoleCreator:config()
    return {
        -- parent = "frmMain",
        -- container = "pnlWorkspace"
    }
end

function ConsoleCreator:defaults()
    return {
        -- Component default properties (e.g., lblStatus = { Caption = "Ready" })
    }
end

function ConsoleCreator:build()
    ---@diagnostic disable-next-line: undefined-global
    local frmConsole = createForm(false)
    frmConsole.Name = "frmConsole"
    frmConsole.Caption = "Console"
    frmConsole.Width = 520
    frmConsole.Height = 310
    frmConsole.Position = poScreenCenter

    local lblConsole = createLabel(frmConsole)
    lblConsole.Parent = frmConsole
    lblConsole.Left = 20
    lblConsole.Top = 16
    lblConsole.Caption = "Console Output:"

    ---@diagnostic disable-next-line: undefined-global
    local lstConsole = createListBox(frmConsole)
    lstConsole.Name = "lstConsole"
    lstConsole.Parent = frmConsole
    lstConsole.Left = 20
    lstConsole.Top = 36
    lstConsole.Width = 464
    lstConsole.Height = 130

    local cmbCommands = createComboBox(frmConsole)
    cmbCommands.Name = "cmbCommands"
    cmbCommands.Parent = frmConsole
    cmbCommands.Left = 20
    cmbCommands.Top = 178
    cmbCommands.Width = 200
    cmbCommands.Style = "csDropDownList"

    local edtCommandInput = createEdit(frmConsole)
    edtCommandInput.Name = "edtCommandInput"
    edtCommandInput.Parent = frmConsole
    edtCommandInput.Left = 230
    edtCommandInput.Top = 178
    edtCommandInput.Width = 254
    edtCommandInput.Text = ""

    return frmConsole
end

function ConsoleCreator:events()
    return ConsoleEvents
end

return ConsoleCreator

end)()

---@type { Names: lua_engine_consoleNames, ConsoleCreator: FormCreator<lua_engine_console_ConsoleActions> }
return {
    Names = {
        Console = "frmConsole"
    },
    ConsoleCreator = ConsoleCreator
}
