---@diagnostic disable: duplicate-doc-field

---@class ExternalProcessReader
---@field PROCESS_VM_READ integer
---@field PROCESS_QUERY_INFORMATION integer
---@field memBuffer integer|nil
---@field cachedPid integer|nil
---@field cachedHandle integer|nil
---@field cachedModule string|nil
---@field cachedBaseAddr integer|nil
local ExternalProcessReader = {
    PROCESS_VM_READ = 0x0010,
    PROCESS_QUERY_INFORMATION = 0x0400,
    memBuffer = nil,
    cachedPid = nil,
    cachedHandle = nil,
    cachedModule = nil,
    cachedBaseAddr = nil
}

---@diagnostic disable-next-line: undefined-global
local IS_LUA_RUNNER = (_lz ~= nil and autoAssemble == nil)

---Allocates a 16-byte buffer inside Cheat Engine's own local process memory once.
---@return integer bufferAddress
function ExternalProcessReader:getBuffer()
    if not self.memBuffer then
        ---@diagnostic disable-next-line: undefined-global
        autoAssemble([[
            alloc(ceObsReadBuf, 16)
            registersymbol(ceObsReadBuf)
        ]], true)
        ---@diagnostic disable-next-line: undefined-global
        self.memBuffer = getAddress("ceObsReadBuf", true)
    end
    return self.memBuffer
end

---Closes any cached process handle cleanly.
function ExternalProcessReader:releaseHandle()
    if not IS_LUA_RUNNER and self.cachedHandle and self.cachedHandle ~= 0 then
        ---@diagnostic disable-next-line: undefined-global
        executeCodeLocalEx("CloseHandle", self.cachedHandle)
    end
    self.cachedHandle = nil
    self.cachedPid = nil
    self.cachedBaseAddr = nil
end

---Finds and caches the base address and open read handle of an external process.
---@param processName string
---@param moduleName string
---@return integer|nil baseAddress, integer|nil handle
function ExternalProcessReader:getCachedProcessContext(processName, moduleName)
    ---@diagnostic disable-next-line: undefined-global
    local pid = getProcessIDFromProcessName(processName)
    if not pid or pid == 0 then
        self:releaseHandle()
        return nil, nil
    end

    if self.cachedPid == pid and self.cachedHandle and self.cachedModule == moduleName and self.cachedBaseAddr then
        return self.cachedBaseAddr, self.cachedHandle
    end

    self:releaseHandle()

    ---@diagnostic disable-next-line: undefined-global
    local modules = enumModules(pid)
    if not modules then
        return nil, nil
    end

    local targetLower = string.lower(moduleName)
    local foundBase = nil
    for _, mod in ipairs(modules) do
        if string.lower(mod.Name) == targetLower then
            foundBase = mod.Address
            break
        end
    end

    if not foundBase then
        return nil, nil
    end

    if IS_LUA_RUNNER then
        self.cachedPid = pid
        self.cachedHandle = pid
        self.cachedModule = moduleName
        self.cachedBaseAddr = foundBase
        return foundBase, pid
    end

    local access = self.PROCESS_VM_READ | self.PROCESS_QUERY_INFORMATION
    ---@diagnostic disable-next-line: undefined-global
    local hProcess = executeCodeLocalEx("OpenProcess", access, 0, pid)
    if not hProcess or hProcess == 0 then
        return nil, nil
    end

    self.cachedPid = pid
    self.cachedHandle = hProcess
    self.cachedModule = moduleName
    self.cachedBaseAddr = foundBase

    return foundBase, hProcess
end

---Checks if the external process is currently open and readable.
---@param processName string
---@param moduleName string
---@return boolean
function ExternalProcessReader:isProcessReady(processName, moduleName)
    local baseAddr, hProcess = self:getCachedProcessContext(processName, moduleName)
    return (baseAddr ~= nil and hProcess ~= nil)
end

---Reads a single byte from an external process at (moduleName + offset) using cached handles.
---@param processName string
---@param moduleName string
---@param offset integer
---@return integer|nil byteValue
function ExternalProcessReader:readExternalByte(processName, moduleName, offset)
    local baseAddr, hProcess = self:getCachedProcessContext(processName, moduleName)
    if not baseAddr or not hProcess then
        return nil
    end

    local targetAddress = baseAddr + offset

    if IS_LUA_RUNNER then
        ---@diagnostic disable-next-line: undefined-global
        local val = readProcessByte(self.cachedPid, targetAddress)
        if val ~= nil then
            return val
        end
        self:releaseHandle()
        return nil
    end

    local buf = self:getBuffer()

    ---@diagnostic disable-next-line: undefined-global
    writeQwordLocal(buf, 0)
    ---@diagnostic disable-next-line: undefined-global
    writeQwordLocal(buf + 8, 0)

    ---@diagnostic disable-next-line: undefined-global
    local ok = executeCodeLocalEx(
        "ReadProcessMemory",
        hProcess,
        targetAddress,
        buf,
        1,
        buf + 8
    )

    if ok and ok ~= 0 then
        ---@diagnostic disable-next-line: undefined-global
        return readBytesLocal(buf, 1)
    end

    -- If read failed (e.g. OBS was closed), invalidate cache so next poll re-acquires cleanly
    self:releaseHandle()
    return nil
end

return ExternalProcessReader