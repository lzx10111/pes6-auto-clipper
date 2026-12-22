package.path = "./src/lib/?.lua;./src/lib/?/init.lua;./dist/?.lua;./dist/?/init.lua;" .. package.path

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