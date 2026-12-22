package.loaded["lua-engine-form"] = nil
package.loaded["lua-engine-console"] = nil
package.loaded["pes6-auto-clipper"] = nil
package.loaded["pes6_match_data_api"] = nil

table.insert(package.searchers, 1, function(moduleName)
    local shortName = moduleName:match("([^%.\\/]+)$") or moduleName
    local file = findTableFile(moduleName)
        or findTableFile(moduleName .. ".lua")
        or findTableFile(shortName)
        or findTableFile(shortName .. ".lua")

    if file then
        local stream = file.Stream
        stream.Position = 0
        ---@diagnostic disable-next-line: undefined-global
        local code = readStringLocal(stream.Memory, stream.Size)
        assert(code and #code > 0, "[TableFile Loader] Empty file: " .. shortName)
        return assert(load(code, "@" .. shortName .. ".lua"))
    end
    return "\n\tno TableFile '" .. moduleName .. ".lua'"
end)

local LEF = require("lua-engine-form")
local luaEC = require("lua-engine-console")
local autoClipper = require("pes6-auto-clipper")
local gameApi = require("pes6-match-data-api")

LEF.FormFactory:clear()

local console = luaEC.ConsoleCreator:init(autoClipper.Names.AutoClipper, "pnlContainer")
local ac = autoClipper.AutoClipperCreator:init(nil, nil, {
    gameApi = gameApi,
    console = console.actions:getConsole()
})

local consoleCommands = console.actions:getCommands()
consoleCommands.registerModule("AutoClipper", ac.actions:getCommands())
console.actions:refreshCommands()

LEF.FormFactory:start()

console:show()