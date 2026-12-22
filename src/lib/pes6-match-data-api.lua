---@diagnostic disable: duplicate-set-field, duplicate-doc-field
-- Auto-generated build

package.preload["ByteDecoder"] = function(...)
---@diagnostic disable: duplicate-doc-field, duplicate-set-field


local String = require("String")
local Bit = require("Bit")

---@class ByteDecoder : String
---@field address table Memory reader wrapper expected to implement `readFieldByIndex(index)`.
---Base decoder class responsible for translating raw packed bytes, bitmasks,
---and custom half-precision floating-point patterns into readable numeric game values.
---Inherits from `String` and serves as the parent class for `Data`.
local ByteDecoder = {}
ByteDecoder.__index = ByteDecoder

setmetatable(ByteDecoder, { __index = String })

---Decodes a numeric value by combining a parity bit from the first byte with a 5-bit base from the second byte.
---Used for fields where the least significant bit (odd/even) is stored in the MSB of `byte1`.
---@param index1 integer Field index of the first byte (provides the parity flag via `>= 128`).
---@param index2 integer Field index of the second byte (provides the base value via `byte2 % 32`).
---@return integer value Decoded integer value (`base * 2 + parity`).
function ByteDecoder:readBaseValueBasedOnParity(index1, index2)
    local byte1 = self.address:readFieldByIndex(index1)
    local byte2 = self.address:readFieldByIndex(index2)

    if not byte1 or not byte2 then return 0 end

    local is_odd = (byte1 >= 128)
    local base = byte2 % 32

    local value = base * 2
    if is_odd then
        value = value + 1
    end

    return value
end

---Decodes a 16-bit custom floating-point value (bfloat16-like layout: 1 sign/unused bit, 8 exponent bits, 7 mantissa bits)
---from two consecutive or paired bytes in memory.
---@param index1 integer Field index of the low byte (LSB).
---@param index2 integer Field index of the high byte (MSB).
---@return number value Decoded floating-point number, or `0` if bytes are nil or exponent is zero.
function ByteDecoder:readBaseValueBasedOnFloatPattern(index1, index2)
    local byte1 = self.address:readFieldByIndex(index1)
    local byte2 = self.address:readFieldByIndex(index2)

    if not byte1 or not byte2 then return 0 end

    local w = byte1 + (byte2 * 256)
    local exponent = math.floor(w / 128) % 256
    local mantissa_bits = w % 128

    if exponent == 0 then
        return 0
    end

    return (1 + mantissa_bits / 128) * (2 ^ (exponent - 127))
end

---Decodes a value distributed across two bytes using cyclic overflow counters (`loops`) and a scaled offset (`position`).
---@param index1 integer Field index of the first byte (fine position).
---@param index2 integer Field index of the second byte (loop counter).
---@param divisor? integer Divisor applied to `byte1` to extract the position offset (defaults to `1`).
---@return integer value Decoded integer value (`loops * 4 + position`).
function ByteDecoder:readBaseValueBasedOnPattern(index1, index2, divisor)
    local byte1 = self.address:readFieldByIndex(index1)
    local byte2 = self.address:readFieldByIndex(index2)

    if not byte1 or not byte2 then return 0 end

    local position = math.floor(byte1 / (divisor or 1))
    local loop_limit = (divisor == 32) and 8 or 16
    local loops = byte2 % loop_limit

    return (loops * 4) + position
end

---Convenience wrapper for `readBaseValueBasedOnPattern` using a divisor of `64` (loop limit `16`).
---@param index1 integer Field index of the first byte.
---@param index2 integer Field index of the second byte.
---@return integer value Decoded integer value.
function ByteDecoder:readBaseValueBasedOnPattern64(index1, index2)
    return self:readBaseValueBasedOnPattern(index1, index2, 64)
end

---Convenience wrapper for `readBaseValueBasedOnPattern` using a divisor of `32` (loop limit `8`).
---@param index1 integer Field index of the first byte.
---@param index2 integer Field index of the second byte.
---@return integer value Decoded integer value.
function ByteDecoder:readBaseValueBasedOnPattern32(index1, index2)
    return self:readBaseValueBasedOnPattern(index1, index2, 32)
end

---Reads a single byte, masks out its highest bit (`0x7F` / parity flag), and divides the remaining 7-bit value.
---@param index integer Field index of the byte to read.
---@param divisor? integer Optional integer divisor to scale down the masked value (defaults to `1`).
---@return integer value Decoded 7-bit integer value, or `0` if the byte cannot be read.
function ByteDecoder:readBaseValueIgnoringParity(index, divisor)
    local byte1 = self.address:readFieldByIndex(index)

    if not byte1 then return 0 end
    divisor = divisor or 1

    local value = Bit.band(byte1, 0x7F)

    return math.floor(value / divisor)
end

---Reads a byte ignoring the parity bit (`0x7F`) and divides the result by `2`.
---@param index integer Field index of the byte to read.
---@return integer value Decoded integer value.
function ByteDecoder:readBaseValueIgnoringParity2(index)
    return self:readBaseValueIgnoringParity(index, 2)
end

---Reads a byte ignoring the parity bit (`0x7F`) and divides the result by `4`.
---@param index integer Field index of the byte to read.
---@return integer value Decoded integer value.
function ByteDecoder:readBaseValueIgnoringParity4(index)
    return self:readBaseValueIgnoringParity(index, 4)
end

---Reads a byte ignoring the parity bit (`0x7F`) and divides the result by `8`.
---@param index integer Field index of the byte to read.
---@return integer value Decoded integer value.
function ByteDecoder:readBaseValueIgnoringParity8(index)
    return self:readBaseValueIgnoringParity(index, 8)
end

return ByteDecoder
end

package.preload["Data"] = function(...)
local ByteDecoder = require("ByteDecoder")
local Json = require("Json")

---@class Data : ByteDecoder
---Core data model base class providing lifecycle hooks for data extraction (`setData`, `updateData`),
---JSON serialization (`toTable`, `toJson`), and binary memory serialization (`writeFieldsToMemory`)
---for external IPC (Inter-Process Communication) consumers.
local Data = {}
Data.__index = Data

setmetatable(Data, { __index = ByteDecoder })

---Abstract lifecycle hook meant to be overridden by leaf data classes.
---Subclasses should implement their specific game memory reading and decoding logic here.
function Data:setData()

end

---Iterates over all nested class instances (`getFieldClasses`) and triggers `child:setData()`.
---Designed for container classes to batch-update their child schemas automatically.
---Note: Nested containers calling `updateData()` inside their own `setData()` may cause redundant updates if invoked from higher-level roots.
function Data:updateData()
    local fields = self:getFieldClasses()

    for _, child in pairs(fields) do
        child:setData()
    end
end

---Recursively converts the instance and its nested `Data` objects (including arrays of `Data` objects)
---into a clean plain Lua table, stripping out methods, metatables, and filtered fields.
---@return table<string, any> tbl Plain Lua dictionary ready for serialization.
function Data:toTable()
    local tbl = {}
    local fields = self:getFields()

    for key, value in pairs(fields) do
        if key ~= "__index" and key ~= "super" and type(value) ~= "function" then
            if type(value) == "table" then
                if type(value.toTable) == "function" then
                    tbl[key] = value:toTable()
                else
                    local subTbl = {}
                    for subKey, subVal in pairs(value) do
                        if type(subVal) == "table" and type(subVal.toTable) == "function" then
                            subTbl[subKey] = subVal:toTable()
                        else
                            subTbl[subKey] = subVal
                        end
                    end
                    tbl[key] = subTbl
                end
            else
                tbl[key] = value
            end
        end
    end

    return tbl
end

---Formats a compact JSON string into a human-readable, multi-line indented layout.
---@param str string Raw compact JSON string.
---@return string formatted Indented JSON string.
local function formatJsonPretty(str)
    local result = ""
    local indent = 0
    local inString = false

    for i = 1, #str do
        local c = str:sub(i, i)

        if c == '"' and str:sub(i-1, i-1) ~= '\\' then
            inString = not inString
        end

        if not inString then
            if c == '{' or c == '[' then
                indent = indent + 1
                result = result .. c .. "\n" .. string.rep("    ", indent)
            elseif c == '}' or c == ']' then
                indent = indent - 1
                result = result .. "\n" .. string.rep("    ", indent) .. c
            elseif c == ',' then
                result = result .. c .. "\n" .. string.rep("    ", indent)
            elseif c == ':' then
                result = result .. ": "
            else
                result = result .. c
            end
        else
            result = result .. c
        end
    end

    return result
end

---Serializes the current object hierarchy into a JSON string.
---@param pretty? boolean If `true`, formats the output with newlines and 4-space indentation.
---@return string jsonString Encoded JSON representation of the object.
function Data:toJson(pretty)
    local cleanTable = self:toTable()
    local jsonString = Json.encode(cleanTable)

    if pretty then
        return formatJsonPretty(jsonString)
    end

    return jsonString
end

---Calculates the total memory footprint (in bytes) required to serialize all active fields
---and nested objects into a contiguous shared memory buffer.
---@param string_max_size? integer Fixed byte allocation per string field (defaults to `32`).
---@return integer total_bytes Total size in bytes.
function Data:getFieldsTotalSize(string_max_size)
    string_max_size = string_max_size or 32
    local total_bytes = 0
    local fields = self:getFields()

    for _, value in pairs(fields) do
        if type(value) == "table" and getmetatable(value) ~= nil then
            total_bytes = total_bytes + value:getFieldsTotalSize(string_max_size)
        else
            total_bytes = total_bytes + self:getValueSize(value, string_max_size)
        end
    end

    return total_bytes
end

---Determines the byte size of a single Lua value for binary memory serialization.
---Layout: Integer = 4 bytes, Float/Double = 8 bytes, Boolean = 1 byte, String = `string_max_size`, Array = sum of elements.
---@param value any The Lua value to measure.
---@param string_max_size? integer Fixed byte allocation for strings (defaults to `32`).
---@return integer bytes Size in bytes (`0` for unsupported types).
function Data:getValueSize(value, string_max_size)
    string_max_size = string_max_size or 32
    local data_type = type(value)

    if data_type == "number" then
        if value % 1 == 0 then
            return 4
        else
            return 8
        end
    elseif data_type == "string" then
        return string_max_size
    elseif data_type == "boolean" then
        return 1
    elseif data_type == "table" then
        local total_table_bytes = 0
        for i = 1, #value do
            total_table_bytes = total_table_bytes + self:getValueSize(value[i], string_max_size)
        end
        return total_table_bytes
    end

    return 0
end

---Serializes all active fields and nested objects sequentially into a shared memory region (IPC)
---in alphabetical field order (`getFieldOrder`), allowing external processes to read structured data directly.
---@param base_address integer Numeric base memory address where writing begins.
---@param string_max_size? integer Fixed byte length allocated per string field (defaults to `32`).
---@return integer current_offset Total number of bytes written to memory.
function Data:writeFieldsToMemory(base_address, string_max_size)
    string_max_size = string_max_size or 32
    local current_offset = 0
    local field_order = self:getFieldOrder()

    for i = 1, #field_order do
        local key = field_order[i]
        local value = self[key]

        if value ~= nil then
            local target_address = base_address + current_offset

            if type(value) == "table" and getmetatable(value) ~= nil then
                local bytes_written = value:writeFieldsToMemory(target_address, string_max_size)
                current_offset = current_offset + bytes_written
            else
                self:writeFieldRecursive(target_address, value, string_max_size)
                current_offset = current_offset + self:getValueSize(value, string_max_size)
            end
        end
    end

    return current_offset
end

---Recursively writes a primitive value or indexed array into process memory using Cheat Engine APIs.
---@param addr integer Target numeric memory address.
---@param val any Value or array to write (`integer`, `double`, `string`, `boolean`, or `table`).
---@param string_max_size? integer Maximum byte length for string fields (defaults to `32`).
function Data:writeFieldRecursive(addr, val, string_max_size)
    string_max_size = string_max_size or 32
    local data_type = type(val)

    if data_type == "number" then
        if val % 1 == 0 then
            writeInteger(addr, val)
        else
            writeDouble(addr, val)
        end
    elseif data_type == "string" then
        local safe_str = val:sub(1, string_max_size)
        writeString(addr, safe_str, false)
    elseif data_type == "boolean" then
        writeByte(addr, val and 1 or 0)
    elseif data_type == "table" then
        local table_offset = 0
        for j = 1, #val do
            self:writeFieldRecursive(addr + table_offset, val[j], string_max_size)
            table_offset = table_offset + self:getValueSize(val[j], string_max_size)
        end
    end
end

---@see Root.getSimpleName
function Data:getSimpleName()
    return "Data"
end

return Data
end

package.preload["Root"] = function(...)
---@diagnostic disable-next-line: duplicate-doc-alias
---@alias GlobalFieldFilter fun(key: string, value: any): boolean

---@type GlobalFieldFilter[]
local globalFilters = {}

---@class Root
---Fundamental base class providing introspection, field serialization,
---global temporary filters, and memory-reading (Cheat Engine) methods for project entities.
local Root = {}
Root.__index = Root

---Registers a temporary global filter predicate applied to `getFields()` across all subclasses.
---If any registered filter returns `true` for `(key, value)`, the field is excluded.
---@param filterFn GlobalFieldFilter Predicate returning `true` to ignore the field.
function Root.addGlobalFilter(filterFn)
    table.insert(globalFilters, filterFn)
end

---Removes all active global filters, restoring normal field introspection.
function Root.clearGlobalFilters()
    globalFilters = {}
end

---Returns the simple identifier name of the current class or subclass.
---Subclasses should override this method; otherwise, it falls back to `"UnnamedClass"`.
---@return string name The simple name of the class, or `"UnnamedClass"` if not overridden.
function Root:getSimpleName()
    return "UnnamedClass"
end

---Retrieves all active fields (properties) of the instance, excluding methods,
---attributes in `ignoredFields()`, and fields matched by active `globalFilters`.
---@return table<string, any> fields A dictionary containing key-value pairs of active fields.
function Root:getFields()
    local fields = {}
    local ignored = {}

    for _, fieldName in ipairs(self:ignoredFields()) do
        ignored[fieldName] = true
    end

    for key, value in pairs(self) do
        if type(value) ~= "function" and not ignored[key] then
            local isFiltered = false
            for _, filterFn in ipairs(globalFilters) do
                if filterFn(key, value) then
                    isFiltered = true
                    break
                end
            end

            if not isFiltered then
                fields[key] = value
            end
        end
    end

    return fields
end

---Filters and returns only the fields that are instances of other classes
---(tables with an assigned metatable), ignoring inheritance metadata.
---@return table<string, table> classes A dictionary of sub-classes or nested entities.
function Root:getFieldClasses()
    local classes = {}

    for key, value in pairs(self) do
        if key ~= "__index" and key ~= "super" and type(value) ~= "function" then
            if type(value) == "table" and getmetatable(value) ~= nil then
                classes[key] = value
            end
        end
    end

    return classes
end

---Generates an alphabetically sorted list of active field names.
---Useful for maintaining a consistent key order during JSON serialization.
---@return string[] field_order An ordered list of property names.
function Root:getFieldOrder()
    local field_order = {}
    local fields = self:getFields()

    for key in pairs(fields) do
        table.insert(field_order, key)
    end

    table.sort(field_order)

    return field_order
end

---Defines which properties should be ignored during field extraction or serialization.
---Child classes should override this method if they need to hide specific attributes.
---@return string[] ignored Names of the fields to exclude.
function Root:ignoredFields()
    return {}
end

---Reads a value from process memory according to the specified data type.
---Falls back to `0` if the address cannot be read (e.g., process detached or invalid pointer).
---@param typeValue integer Data type code: `1` = Byte, `2` = SmallInteger (2 bytes), `3` = Integer (4 bytes), `4` = Qword (8 bytes), `5` = Float.
---@param address string Memory address in hexadecimal format (e.g., `"00A1B2C3"`).
---@return number value The value read from memory, or `0` if unreadable or invalid type.
function Root:readByType(typeValue, address)
    if typeValue == 1 then
        return readByte(address) or 0
    end
    if typeValue == 2 then
        return readSmallInteger(address) or 0
    end
    if typeValue == 3 then
        return readInteger(address) or 0
    end
    if typeValue == 4 then
        return readQword(address) or 0
    end
    if typeValue == 5 then
        return readFloat(address) or 0
    end

    return 0
end

---Reads a linear sequence of values from memory and returns them as a one-dimensional array.
---@param address string Starting memory address in hexadecimal format.
---@param len integer Total number of elements to read.
---@param interval integer Byte offset (step) between each consecutive element.
---@param typeValue? integer Data type code to read (defaults to `1` / Byte).
---@return number[] arr An array containing the extracted values.
function Root:getArrayFromAddress(address, len, interval, typeValue)
    typeValue = typeValue or 1
    local arr = {}

    for i = 1, len do
        arr[i] = self:readByType(typeValue, address)
        address = string.format("%X", tonumber(address, 16) + interval)
    end

    return arr
end

---Reads a matrix-like structure from memory and returns it as a two-dimensional array (array of arrays).
---@param address string Starting memory address in hexadecimal format.
---@param len integer Number of rows (outer arrays) to read.
---@param interval integer Byte offset (step) between the start of one row and the next.
---@param typeValue? integer Data type code to read (defaults to `1` / Byte).
---@param sublen integer Number of elements (columns) within each row, read with a 1-byte step.
---@return number[][] arr A two-dimensional matrix containing the extracted values.
function Root:getDoubleArrayFromAddress(address, len, interval, typeValue, sublen)
    typeValue = typeValue or 1
    local arr = {}

    for i = 1, len do
        arr[i] = self:getArrayFromAddress(address, sublen, 1, typeValue)
        address = string.format("%X", tonumber(address, 16) + interval)
    end

    return arr
end

return Root
end

package.preload["String"] = function(...)
local Root = require("Root")

---@class String : Root
---Utility base class providing human-readable string serialization (`toString` and `toPrettyString`)
---for debugging class instances, nested entities, and memory arrays in console output.
local String = {}
String.__index = String

setmetatable(String, { __index = Root })

---Serializes the object and its active fields into a single-line compact string representation.
---Recursively calls `toString()` on nested class instances if available.
---@return string str Single-line formatted representation (e.g., `"ClassName [ key=value, ... ]"`).
function String:toString()
    local str = string.format("%s [ ", self:getSimpleName())
    local fields = self:getFields()
    local has_content = false

    if next(fields) ~= nil then
        has_content = true
        for key, value in pairs(fields) do
            if key ~= "__index" and key ~= "super" and type(value) ~= "function" then
                if type(value) == "table" and getmetatable(value) ~= nil and type(value.toString) == "function" then
                    str = str .. value:toString() .. ", "
                else
                    str = str .. key .. "=" .. self:typeTostring(value) .. ", "
                end
            end
        end
    end

    if has_content then
        str = str:sub(1, -3)
    end

    return str .. " ]"
end

---Serializes the object and its active fields into a multi-line indented string representation.
---Recursively formats nested class instances and multidimensional arrays.
---@param indent_level? integer Base number of spaces for indentation (defaults to `6`).
---@return string str Multi-line formatted string block.
function String:toPrettyString(indent_level)
    indent_level = indent_level or 6
    local current_indent = string.rep(" ", indent_level)
    local next_indent = string.rep(" ", indent_level + 4)

    local str = string.format("%s [\n", self:getSimpleName())
    local fields = self:getFields()
    local has_content = false

    if next(fields) ~= nil then
        has_content = true
        for key, value in pairs(fields) do
            if type(value) == "table" and getmetatable(value) ~= nil then
                str = str .. next_indent .. value:toPrettyString(indent_level + 4) .. ",\n"
            else
                str = str .. next_indent .. key .. " = " .. self:typeToPrettyString(value, indent_level + 4) .. ",\n"
            end
        end
    end

    if has_content then
        str = str:sub(1, -3) .. "\n"
    end

    return str .. current_indent .. "]"
end

---Converts a primitive value or a 1D/nested indexed table into a compact inline string.
---@param v any Value or array table to format.
---@return string str Formatted string representation (e.g., `"{ 1, 2, 3 }"`).
function String:typeTostring(v)
    if type(v) ~= "table" then
        return tostring(v)
    end

    local str = "{ "
    for i = 1, #v do
        str = str .. self:typeTostring(v[i]) .. ", "
    end

    if #v > 0 then
        str = str:sub(1, -3)
    end

    return str .. " }"
end

---Converts a primitive value, 1D array, or 2D matrix into a readable string,
---applying multi-line indentation if the table is a matrix.
---@param v any Value, array, or matrix table to format.
---@param indent_level? integer Current indentation level in spaces (defaults to `0`).
---@return string str Formatted inline or multi-line string.
function String:typeToPrettyString(v, indent_level)
    indent_level = indent_level or 0
    if type(v) ~= "table" then
        return tostring(v)
    end

    local is_matrix = type(v[1]) == "table"

    if not is_matrix then
        local str = "{ "
        for i = 1, #v do
            str = str .. tostring(v[i]) .. ", "
        end
        if #v > 0 then str = str:sub(1, -3) end
        return str .. " }"
    else
        local current_indent = string.rep(" ", indent_level)
        local next_indent = string.rep(" ", indent_level + 4)
        local str = "{\n"

        for i = 1, #v do
            str = str .. next_indent .. self:typeToPrettyString(v[i], indent_level + 4) .. ",\n"
        end

        if #v > 0 then str = str:sub(1, -3) .. "\n" end
        return str .. current_indent .. "}"
    end
end

---@see Root.getSimpleName
function String:getSimpleName()
    return "String"
end

return String
end

package.preload["Address"] = function(...)
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field

local Data = require("Data")

---@alias HexAddress string|integer
---@alias OffsetValue string|integer

---@class Address : Data
---@field baseAddress string Initial resolved base uppercase hexadecimal memory address (after applying `baseOffset`).
---@field address string Current resolved memory address string (after traversing `pointerOffsets` if any).
---@field typeValue integer[] Array of data type codes (`1`=Byte, `2`=SmallInt, `3`=Int, `4`=Qword, `5`=Float) indexed by field.
---@field offset integer[] Array of decimal byte offsets relative to `address`, indexed by field.
---@field pointerOffsets? OffsetValue[] Optional array of pointer offsets for multi-level pointer resolution.
---Memory address and multi-level pointer resolver class.
---Supports raw hex strings (`"7898A4"`), numeric hex literals (`0x7898A4`),
---and module-relative addresses (`"example.exe+34546F"`).
local Address = {}
Address.__index = Address

setmetatable(Address, { __index = Data })

---Splits a module-relative address string (e.g., `"example.exe+34546F"`) into its module prefix and hex offset.
---@param addrStr string Address string to inspect.
---@return string prefix Module prefix including `+` (e.g., `"example.exe+"`), or `""`.
---@return string hexPart Hexadecimal offset portion.
local function splitModuleAddress(addrStr)
    local modName, hexPart = addrStr:match("^(.+)%+([0-9a-fA-FxX]+)$")
    if modName and hexPart then
        return modName .. "+", hexPart
    end
    return "", addrStr
end

---Normalizes a numeric address, hex string, or module-relative address (`"exe+HEX"`)
---into a standardized format with an uppercase hexadecimal portion.
---@param addr? HexAddress Address as integer (`0x7898A4`), hex string (`"7898A4"`), or module offset (`"example.exe+34546F"`).
---@return string normalized Normalized address string (defaults to `"0"`).
local function normalizeHex(addr)
    if type(addr) == "number" then
        return string.format("%X", addr)
    elseif type(addr) == "string" and addr ~= "" then
        local prefix, hexPart = splitModuleAddress(addr)
        local cleanHex = (hexPart:gsub("^0[xX]", "")):upper()
        return prefix .. cleanHex
    end
    return "0"
end

---Normalizes a single offset into a decimal integer.
---Numbers (e.g., `0x23`, `-58`) are used as-is; strings (e.g., `"23"`, `"0x23"`) are parsed as base-16.
---@param offset? OffsetValue Offset value as integer or hex string.
---@return integer decOffset Decimal byte offset.
local function normalizeOffset(offset)
    if type(offset) == "number" then
        return offset
    elseif type(offset) == "string" then
        return tonumber(offset, 16) or 0
    end
    return 0
end

---Creates a new instance of `Address`.
---@param o? table Optional initial table of properties.
---@return Address instance The newly created `Address` object.
function Address:new(o)
    o = o or {}
    setmetatable(o, self)
    return o
end

---Factory method that initializes an `Address` object and resolves its target memory location.
---First applies `baseOffset` to `baseAddress`, then resolves `pointerOffsets` if provided.
---@param baseAddress HexAddress Starting memory address (`"7898A4"`, `0x7898A4`, or `"example.exe+34546F"`).
---@param offsets? integer[] List of decimal byte offsets for individual fields.
---@param typeValues? integer[] List of Cheat Engine data type codes corresponding to each offset.
---@param baseOffset? OffsetValue Optional fixed byte offset added directly to `baseAddress` before pointer resolution.
---@param pointerOffsets? OffsetValue[] Optional array of pointer offsets (e.g., `{ 0x0 }`, `{ 0x10, 0x24 }`) to dereference via `setPointer`.
---@return Address addrObj Configured and resolved `Address` instance.
function Address:create(baseAddress, offsets, typeValues, baseOffset, pointerOffsets)
    local resolvedBase = normalizeHex(baseAddress)

    if baseOffset ~= nil and baseOffset ~= 0 then
        resolvedBase = Address.add(resolvedBase, baseOffset)
    end

    local addrObj = self:new({
        baseAddress    = resolvedBase,
        address        = resolvedBase,
        typeValue      = typeValues or {},
        offset         = offsets or {},
        pointerOffsets = pointerOffsets
    })

    if pointerOffsets and #pointerOffsets > 0 then
        addrObj:setPointer(resolvedBase, pointerOffsets)
    end

    return addrObj
end

---Re-evaluates and updates the resolved `address` by traversing `pointerOffsets` again from `baseAddress`.
function Address:refresh()
    if self.baseAddress and self.pointerOffsets and #self.pointerOffsets > 0 then
        self:setPointer(self.baseAddress, self.pointerOffsets)
    end
end

---Convenience builder that creates a resolved `Address` object and injects it into a new instance of `TargetClass`.
---@generic T : Data
---@param TargetClass T Data schema class implementing `:new({ address = ... })`.
---@param baseAddress HexAddress Starting memory address (`"7898A4"`, `0x7898A4`, or `"example.exe+34546F"`).
---@param offsets? integer[] List of decimal byte offsets for individual fields.
---@param typeValues? integer[] List of data type codes corresponding to each offset.
---@param baseOffset? OffsetValue Optional fixed byte offset added directly to `baseAddress`.
---@param pointerOffsets? OffsetValue[] Optional array of pointer offsets for multi-level pointer resolution.
---@return T instance New instance of `TargetClass` bound to the resolved `Address`.
function Address:build(TargetClass, baseAddress, offsets, typeValues, baseOffset, pointerOffsets)
    if not TargetClass then
        error("Error: 'TargetClass' is nil. Did you forget to require the class or misspell its name?")
    end

    local addrObj = self:create(baseAddress, offsets, typeValues, baseOffset, pointerOffsets)
    return TargetClass:new({ address = addrObj })
end

---@see Root.getSimpleName
function Address:getSimpleName()
    return "Address"
end

---Traverses a multi-level pointer chain starting from `address` and updates `self.address` to the final target.
---Sets `self.address` to `"0"` if any intermediate pointer evaluates to `nil` or `0` (null pointer).
---@param address HexAddress Base address to start dereferencing from.
---@param pointerOffsets OffsetValue[] Ordered array of pointer offsets (`integer` or hex `string`).
function Address:setPointer(address, pointerOffsets)
    self.address = normalizeHex(address)
    for i = 1, #pointerOffsets do
        local value = self:readByType(3, self.address)
        if not value or value == 0 then
            self.address = "0"
            return
        end
        self.address = string.format("%X", value)
        self.address = self:addValueToAddress(pointerOffsets[i])
    end
end

---Adds a byte offset (`integer` or hex `string`) to the instance's current resolved `address`.
---@param value OffsetValue Offset to add.
---@return string hexAddress Resulting address string.
function Address:addValueToAddress(value)
    return Address.add(self.address, value)
end

---Calculates the target address for a specific field by adding its configured offset to `self.address`.
---@param index integer 1-based field index in `self.offset`.
---@return string|nil hexAddress Target address string, or `nil` if the field index does not exist.
function Address:addOffsetToAddress(index)
    local offset = self.offset[index]
    if offset == nil then return nil end
    return Address.add(self.address, offset)
end

---Reads a field's value from memory using its configured type and offset at the given `index`.
---Falls back to `0` if the index is out of bounds or the memory address is unreadable.
---@param index integer 1-based index matching entries in `self.offset` and `self.typeValue`.
---@return number value The value read from memory, or `0` if out of bounds or unreadable.
function Address:readFieldByIndex(index)
    local typeValue = self.typeValue[index]
    local address = self:addOffsetToAddress(index)
    if typeValue == nil or address == nil then return 0 end
    return self:readByType(typeValue, address)
end

---Static utility that adds an offset (`integer` or hex `string`) to a base address (`HexAddress`).
---Preserves module prefixes (e.g., `Address.add("example.exe+34546F", 4)` -> `"example.exe+345473"`).
---@param hexAddress? HexAddress Base address as hex string, integer, or `"module.exe+HEX"` (defaults to `"0"`).
---@param valueToAdd? OffsetValue Offset to add as integer or hex string (defaults to `0`).
---@return string result Resulting uppercase hexadecimal address string (with module prefix if present).
function Address.add(hexAddress, valueToAdd)
    local normalized = normalizeHex(hexAddress)
    local prefix, hexPart = splitModuleAddress(normalized)

    local baseDecimal = tonumber(hexPart, 16) or 0
    local addDecimal = normalizeOffset(valueToAdd)

    return prefix .. string.format("%X", baseDecimal + addDecimal)
end

return Address
end

package.preload["Bit"] = function(...)
---@class Bit
---Lightweight bitwise operation wrapper using native Lua 5.3+ bitwise operators (`&`, `>>`).
---Used for unpacking bitfields and masking parity bits from raw game memory bytes.
local Bit = {}

---Performs a bitwise AND operation between two integers (`a & b`).
---Commonly used with bitmasks (e.g., `0x7F` to strip the most significant parity bit).
---@param a integer First integer operand.
---@param b integer Second integer operand (bitmask).
---@return integer result Resulting integer after bitwise AND.
function Bit.band(a, b)
    return a & b
end

---Performs a logical right bit-shift (`a >> b`).
---Shifts the bits of `a` to the right by `b` positions, filling vacated upper bits with zeros.
---@param a integer Integer value to shift.
---@param b integer Number of bit positions to shift right.
---@return integer result Resulting shifted integer.
function Bit.rshift(a, b)
    return a >> b
end

return Bit
end

package.preload["Json"] = function(...)
---@class Json
---Lightweight, standalone JSON serializer and parser module for converting
---Lua tables/primitives into JSON strings (`encode`) and vice versa (`decode`).
local Json = {}

---Escapes special control characters and quotes in a string, wrapping it in double quotes.
---@param s string Raw input string.
---@return string escaped JSON-safe quoted string.
local function escapeStr(s)
    s = s:gsub("\\", "\\\\")
    s = s:gsub('"', '\\"')
    s = s:gsub("\n", "\\n")
    s = s:gsub("\r", "\\r")
    s = s:gsub("\t", "\\t")
    return '"' .. s .. '"'
end

---Determines whether a Lua table should be serialized as a contiguous 1-based JSON array
---rather than a key-value JSON object.
---@param t table Table to inspect.
---@return boolean isArr `true` if `t` is a sequential 1-based array with no holes; `false` otherwise.
local function isArray(t)
    local count = 0
    for k, _ in pairs(t) do
        if type(k) ~= "number" or k <= 0 or math.floor(k) ~= k then
            return false
        end
        count = count + 1
    end
    for i = 1, count do
        if t[i] == nil then return false end
    end
    return true
end

---Serializes a Lua value (table, string, number, boolean, or nil) into a compact JSON string.
---@param val any The Lua value or nested table structure to encode.
---@return string jsonString Compact JSON string representation.
function Json.encode(val)
    local t = type(val)
    if val == nil then
        return "null"
    elseif t == "boolean" or t == "number" then
        return tostring(val)
    elseif t == "string" then
        return escapeStr(val)
    elseif t == "table" then
        local parts = {}
        if isArray(val) then
            for i = 1, #val do
                parts[i] = Json.encode(val[i])
            end
            return "[" .. table.concat(parts, ",") .. "]"
        else
            for k, v in pairs(val) do
                table.insert(parts, escapeStr(tostring(k)) .. ":" .. Json.encode(v))
            end
            return "{" .. table.concat(parts, ",") .. "}"
        end
    else
        return '"' .. tostring(val) .. '"'
    end
end

---Parses a JSON-formatted string and converts it back into its corresponding Lua value or table.
---Throws a runtime error if the input is not a string or contains malformed JSON syntax.
---@param str string Valid JSON string to parse.
---@return any result Decoded Lua value (`table`, `string`, `number`, `boolean`, or `nil`).
function Json.decode(str)
    if type(str) ~= "string" then error("Expected string for JSON decode") end
    local pos = 1
    local len = #str

    local function skipWhitespace()
        while pos <= len do
            local c = str:sub(pos, pos)
            if c == " " or c == "\t" or c == "\n" or c == "\r" then
                pos = pos + 1
            else
                break
            end
        end
    end

    local parseValue

    local function parseString()
        pos = pos + 1
        local res = {}
        while pos <= len do
            local c = str:sub(pos, pos)
            if c == '"' then
                pos = pos + 1
                return table.concat(res)
            elseif c == "\\" then
                local nxt = str:sub(pos + 1, pos + 1)
                if nxt == '"' or nxt == "\\" or nxt == "/" then table.insert(res, nxt)
                elseif nxt == "b" then table.insert(res, "\b")
                elseif nxt == "f" then table.insert(res, "\f")
                elseif nxt == "n" then table.insert(res, "\n")
                elseif nxt == "r" then table.insert(res, "\r")
                elseif nxt == "t" then table.insert(res, "\t")
                elseif nxt == "u" then
                    local hex = str:sub(pos + 2, pos + 5)
                    local code = tonumber(hex, 16)
                    if code and code < 128 then table.insert(res, string.char(code)) end
                    pos = pos + 4
                end
                pos = pos + 2
            else
                table.insert(res, c)
                pos = pos + 1
            end
        end
        error("Unterminated string in JSON")
    end

    local function parseNumber()
        local startPos = pos
        while pos <= len do
            local c = str:sub(pos, pos)
            if c:match("[%d%.%+%-eE]") then
                pos = pos + 1
            else
                break
            end
        end
        local num = tonumber(str:sub(startPos, pos - 1))
        if not num then error("Invalid number in JSON") end
        return num
    end

    local function parseArray()
        pos = pos + 1
        local arr = {}
        skipWhitespace()
        if str:sub(pos, pos) == "]" then
            pos = pos + 1
            return arr
        end
        while true do
            skipWhitespace()
            table.insert(arr, parseValue())
            skipWhitespace()
            local c = str:sub(pos, pos)
            if c == "]" then
                pos = pos + 1
                return arr
            elseif c == "," then
                pos = pos + 1
            else
                error("Expected ',' or ']' in JSON array")
            end
        end
    end

    local function parseObject()
        pos = pos + 1
        local obj = {}
        skipWhitespace()
        if str:sub(pos, pos) == "}" then
            pos = pos + 1
            return obj
        end
        while true do
            skipWhitespace()
            if str:sub(pos, pos) ~= '"' then error("Expected string key in JSON object") end
            local key = parseString()
            skipWhitespace()
            if str:sub(pos, pos) ~= ":" then error("Expected ':' after key in JSON object") end
            pos = pos + 1
            skipWhitespace()
            obj[key] = parseValue()
            skipWhitespace()
            local c = str:sub(pos, pos)
            if c == "}" then
                pos = pos + 1
                return obj
            elseif c == "," then
                pos = pos + 1
            else
                error("Expected ',' or '}' in JSON object")
            end
        end
    end

    parseValue = function()
        skipWhitespace()
        local c = str:sub(pos, pos)
        if c == '"' then return parseString()
        elseif c == "{" then return parseObject()
        elseif c == "[" then return parseArray()
        elseif c == "t" and str:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
        elseif c == "f" and str:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
        elseif c == "n" and str:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
        elseif c:match("[%d%-]") then return parseNumber()
        else error("Unexpected character in JSON at pos " .. pos .. ": " .. c)
        end
    end

    local result = parseValue()
    skipWhitespace()
    return result
end

return Json
end

package.preload["Math"] = function(...)
---@class Math
---Static math utility module providing helper functions for generating
---offset sequences, repeated type arrays, and clamping numeric ranges.
local Math = {}

---Generates an array of consecutive multiples starting from `0`.
---Useful for building uniform byte offset arrays (e.g., `Math.multiples(4, 3)` -> `{ 0, 4, 8 }`).
---@param number integer Base step or multiplier value.
---@param count integer Total number of elements to generate.
---@return integer[] result Array containing `count` multiples starting at `0`.
function Math.multiples(number, count)
    local result = {}
    for i = 0, count - 1 do
        table.insert(result, i * number)
    end
    return result
end

---Generates an array containing `count` copies of the specified `number`.
---Useful for building uniform `typeValues` arrays for `Address` (e.g., `Math.replicate(1, 3)` -> `{ 1, 1, 1 }`).
---@param number integer Value to repeat.
---@param count integer Number of times to repeat the value.
---@return integer[] result Array populated with `count` instances of `number`.
function Math.replicate(number, count)
    local result = {}
    for i = 1, count do
        table.insert(result, number)
    end
    return result
end

---Restricts a numeric value within the inclusive `[min, max]` range.
---@param value number Input number to clamp.
---@param min number Lower bound.
---@param max number Upper bound.
---@return number clamped The clamped value between `min` and `max`.
function Math.clamp(value, min, max)
    if value < min then return min end
    if value > max then return max end
    return value
end

return Math
end

package.preload["MatchPlayers"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")

---@class PlayerRosterEntry
---@field id integer Zero-based player identifier within the team (`0`–`31`).
---@field slotIndex integer Global memory slot index across both teams (`0`–`63`).
---@field shirtNumber integer Player jersey number (`1`-based).
---@field name string Clean null-terminated player name.

---@class MatchPlayers : Data
---@field home PlayerRosterEntry[] List of registered players for the home team.
---@field away PlayerRosterEntry[] List of registered players for the away team.
---Reads and stores the active home and away team player rosters (ID, global slot, shirt number, and name) from game memory.
local MatchPlayers = {}
MatchPlayers.__index = MatchPlayers

setmetatable(MatchPlayers, { __index = Data })

local PLAYERS_BASE_ADDR = "03BCF550"
local PLAYER_STRUCT_SIZE = 0x348
local NAME_OFFSET = 0x138
local TEAM_SLOT_COUNT = 32

---@see Data.setData
function MatchPlayers:setData()
    self.home = self:getTeamPlayers(0)
    self.away = self:getTeamPlayers(TEAM_SLOT_COUNT)
end

---@see Root.getSimpleName
function MatchPlayers:getSimpleName()
    return "MatchPlayers"
end

---Reads and trims a null-terminated player name string from the specified memory address.
---@param nameAddrHex string Hexadecimal memory address pointing to the player's name buffer.
---@return string cleanName Trimmed player name, or `""` if unreadable.
function MatchPlayers:readPlayerName(nameAddrHex)
    local rawName = readString(nameAddrHex, 32) or ""
    return rawName:match("^([^%z]+)") or ""
end

---Iterates through all player slots for a single team starting at `startSlot` and extracts valid player entries.
---@param startSlot integer Starting global slot offset (`0` for home team, `32` for away team).
---@return PlayerRosterEntry[] players Array of valid player objects found in memory.
function MatchPlayers:getTeamPlayers(startSlot)
    local players = {}

    for i = 0, TEAM_SLOT_COUNT - 1 do
        local slotIndex = startSlot + i
        local slotOffset = slotIndex * PLAYER_STRUCT_SIZE
        local playerAddr = Address:create(PLAYERS_BASE_ADDR, { 0, NAME_OFFSET }, { 1 }, slotOffset)
        local rawShirt = playerAddr:readFieldByIndex(1) or 255
        local nameAddrHex = playerAddr:addOffsetToAddress(2)
        local name = nameAddrHex and self:readPlayerName(nameAddrHex) or ""

        if rawShirt ~= 255 and name ~= "" and name ~= "No registrado" then
            table.insert(players, {
                id          = i,
                slotIndex   = slotIndex,
                shirtNumber = rawShirt + 1,
                name        = name
            })
        end
    end

    return players
end

---Searches for a specific player entry by their team-relative ID (`0`–`31`).
---@param side "home"|"away" Team side identifier.
---@param playerId integer Zero-based player identifier within the team.
---@return PlayerRosterEntry|nil player Matching player entry, or `nil` if not found.
function MatchPlayers:findPlayer(side, playerId)
    local list = (side == "away") and self.away or self.home
    if not list then return nil end

    for _, player in ipairs(list) do
        if player.id == playerId then
            return player
        end
    end
    return nil
end

return MatchPlayers
end

package.preload["MatchStateReader"] = function(...)
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field

local Data = require("Data")

---@class MatchStateReader : Data
---@field phase MatchPhase Current match lifecycle phase identifier from `MatchStateReader.Phases`.
---@field isMatchActive boolean Whether gameplay is actively running (clock ticking and within match duration bounds).
---@field isInterval boolean Whether the match is currently in a half-time / interval menu screen.
---@field preMatchMenuState integer Raw byte from `pes6.exe+A8634C` (`1` when the pre-match formation menu is active).
---@field firstHalfEnd integer Flag (`1` = true, `0` = false) indicating the end of the first half.
---@field secondHalfEnd integer Flag (`1` = true, `0` = false) indicating the end of regular second half.
---@field extraTimeFirstHalfEnd integer Flag (`1` = true, `0` = false) indicating the end of the first extra time period.
---@field extraTimeSecondHalfEnd integer Flag (`1` = true, `0` = false) indicating the end of the second extra time period.
---@field penaltyShootoutEnd integer Flag (`1` = true, `0` = false) indicating the end of the penalty shootout.
---@field fullTime integer Flag (`1` = true, `0` = false) indicating the match has completely concluded.
---@field intervalMenuState integer Raw byte from `pes6.exe+CCF404` (`5` indicates interval/half-time menu is visible).
---@field matchTimer integer Current match elapsed time in internal engine ticks.
---@field matchInterval integer Encoded current interval index (`0`–`5`) derived from period end flags.
---@field inMatch integer Flag (`1` = in match, `0` = outside match) from game memory.
---@field periodIndicator integer Current period index (`0` = 1st Half, `1` = 2nd Half, `2` = ET 1st, `3` = ET 2nd, `4` = Penalties).
---@field timeScaleFactor number Float multiplier governing match clock speed relative to real-time duration.
---@field engineClockState integer Game engine clock state (`1` = clock running, `0` = stopped/paused).
---Tracks match lifecycle phases, period flags, timers, and menu states using a finite-state transition machine in PES 6.
local MatchStateReader = {}
MatchStateReader.__index = MatchStateReader

setmetatable(MatchStateReader, { __index = Data })

---@enum MatchPhase
MatchStateReader.Phases = {
    PRE_MATCH                          = "PRE_MATCH",
    MATCH_START                        = "MATCH_START",

    FIRST_HALF_START                   = "FIRST_HALF_START",
    FIRST_HALF_IN_PROGRESS             = "FIRST_HALF_IN_PROGRESS",
    FIRST_HALF_END                     = "FIRST_HALF_END",
    FIRST_HALF_INTERVAL                = "FIRST_HALF_INTERVAL",

    SECOND_HALF_START                  = "SECOND_HALF_START",
    SECOND_HALF_IN_PROGRESS            = "SECOND_HALF_IN_PROGRESS",
    SECOND_HALF_END                    = "SECOND_HALF_END",
    SECOND_HALF_INTERVAL               = "SECOND_HALF_INTERVAL",

    EXTRA_TIME_FIRST_HALF_START        = "EXTRA_TIME_FIRST_HALF_START",
    EXTRA_TIME_FIRST_HALF_IN_PROGRESS  = "EXTRA_TIME_FIRST_HALF_IN_PROGRESS",
    EXTRA_TIME_FIRST_HALF_END          = "EXTRA_TIME_FIRST_HALF_END",
    EXTRA_TIME_FIRST_HALF_INTERVAL     = "EXTRA_TIME_FIRST_HALF_INTERVAL",

    EXTRA_TIME_SECOND_HALF_START       = "EXTRA_TIME_SECOND_HALF_START",
    EXTRA_TIME_SECOND_HALF_IN_PROGRESS = "EXTRA_TIME_SECOND_HALF_IN_PROGRESS",
    EXTRA_TIME_SECOND_HALF_END         = "EXTRA_TIME_SECOND_HALF_END",
    EXTRA_TIME_SECOND_HALF_INTERVAL    = "EXTRA_TIME_SECOND_HALF_INTERVAL",

    PENALTY_SHOOTOUT_START             = "PENALTY_SHOOTOUT_START",
    PENALTY_SHOOTOUT_IN_PROGRESS       = "PENALTY_SHOOTOUT_IN_PROGRESS",
    PENALTY_SHOOTOUT_END               = "PENALTY_SHOOTOUT_END",

    FULL_TIME                          = "FULL_TIME",
    POST_MATCH                         = "POST_MATCH",
    MATCH_PAUSED                       = "MATCH_PAUSED"
}

MatchStateReader.phase = MatchStateReader.Phases.PRE_MATCH
MatchStateReader.isMatchActive = false
MatchStateReader.isInterval = false

---Reads the pre-match formation menu state (`pes6.exe+A8634C`).
---@return integer
function MatchStateReader:getPreMatchMenuState()
    return readByte("pes6.exe+A8634C")
end

---Reads the current elapsed match timer in engine ticks (`pes6.exe+37E098C`).
---@return integer
function MatchStateReader:getMatchTimer()
    return readInteger("pes6.exe+37E098C")
end

---Reads whether the game is currently inside a match session (`pes6.exe+36635CC`).
---@return integer
function MatchStateReader:getInMatch()
    return readByte("pes6.exe+36635CC")
end

---Reads the current period index (`pes6.exe+37E148D`).
---@return integer
function MatchStateReader:getPeriodIndicator()
    return readByte("pes6.exe+37E148D")
end

---Reads the float time scale factor governing match clock speed (`pes6.exe+37E147C`).
---@return number
function MatchStateReader:getTimeScaleFactor()
    return readFloat("pes6.exe+37E147C")
end

---Reads the engine clock running state (`pes6.exe+C104F4`).
---@return integer
function MatchStateReader:getEngineClockState()
    return readByte("pes6.exe+C104F4")
end

---Reads the first-half end flag (`pes6.exe+3689F3F`).
---@return integer
function MatchStateReader:getFirstHalfEnd()
    return readByte("pes6.exe+3689F3F")
end

---Reads the second-half end flag (`pes6.exe+3689F40`).
---@return integer
function MatchStateReader:getSecondHalfEnd()
    return readByte("pes6.exe+3689F40")
end

---Reads the extra-time first-half end flag (`pes6.exe+3689F41`).
---@return integer
function MatchStateReader:getExtraTimeFirstHalfEnd()
    return readByte("pes6.exe+3689F41")
end

---Reads the extra-time second-half end flag (`pes6.exe+3689F42`).
---@return integer
function MatchStateReader:getExtraTimeSecondHalfEnd()
    return readByte("pes6.exe+3689F42")
end

---Reads the penalty shootout end flag (`pes6.exe+3689F43`).
---@return integer
function MatchStateReader:getPenaltyShootoutEnd()
    return readByte("pes6.exe+3689F43")
end

---Reads the full-time match conclusion flag (`pes6.exe+3689F44`).
---@return integer
function MatchStateReader:getFullTime()
    return readByte("pes6.exe+3689F44")
end

---Reads the interval/halftime menu state byte (`pes6.exe+CCF404`).
---@return integer
function MatchStateReader:getIntervalMenuState()
    return readByte("pes6.exe+CCF404")
end

---Checks whether the match clock is actively ticking and within valid match duration bounds.
---@return boolean
function MatchStateReader:isMatchActiveForKickoff()
    if self.engineClockState ~= 1 then
        return false
    end

    if not self.timeScaleFactor or self.timeScaleFactor == 0 or not self.matchTimer then
        return false
    end

    local totalMatchDuration = 162000 / self.timeScaleFactor
    return self.matchTimer > 0 and self.matchTimer < totalMatchDuration
end

---Derives a numeric interval index (`0`–`5`) from the current period end flags.
---@return integer
function MatchStateReader:getMatchInterval()
    if self.fullTime == 1 then
        return 4
    end

    if self.firstHalfEnd == 1 then
        return 0
    end

    if self.secondHalfEnd == 1 then
        return 1
    end

    if self.extraTimeFirstHalfEnd == 1 then
        return 2
    end

    if self.extraTimeSecondHalfEnd == 1 then
        return 3
    end

    return 5
end

---@see Data.setData
function MatchStateReader:setData()
    self.firstHalfEnd = self:getFirstHalfEnd()
    self.secondHalfEnd = self:getSecondHalfEnd()
    self.extraTimeFirstHalfEnd = self:getExtraTimeFirstHalfEnd()
    self.extraTimeSecondHalfEnd = self:getExtraTimeSecondHalfEnd()
    self.penaltyShootoutEnd = self:getPenaltyShootoutEnd()
    self.fullTime = self:getFullTime()
    self.intervalMenuState = self:getIntervalMenuState()

    self.preMatchMenuState = self:getPreMatchMenuState()
    self.matchTimer = self:getMatchTimer()
    self.matchInterval = self:getMatchInterval()
    self.inMatch = self:getInMatch()
    self.periodIndicator = self:getPeriodIndicator()
    self.timeScaleFactor = self:getTimeScaleFactor()
    self.engineClockState = self:getEngineClockState()

    self.isMatchActive = self:isMatchActiveForKickoff()
    self.isInterval = (self.inMatch == 1 and self.intervalMenuState == 5)

    self:updatePhase()
end

local Phases = MatchStateReader.Phases

local TRANSITIONS = {
    { from = Phases.PRE_MATCH,                          to = Phases.MATCH_START,                        flag = "preMatchMenuState",      val = 1 },

    -- 1st Half
    { from = Phases.FIRST_HALF_START,                   to = Phases.FIRST_HALF_IN_PROGRESS,             active = true },
    { from = Phases.FIRST_HALF_IN_PROGRESS,             to = Phases.FIRST_HALF_END,                     flag = "firstHalfEnd",           val = 1 },
    { from = Phases.FIRST_HALF_END,                     to = Phases.FIRST_HALF_INTERVAL,                interval = true },
    { from = Phases.FIRST_HALF_INTERVAL,                to = Phases.SECOND_HALF_START,                  interval = false,                notFlag = "firstHalfEnd" },

    -- 2nd Half
    { from = Phases.SECOND_HALF_START,                  to = Phases.SECOND_HALF_IN_PROGRESS,            active = true,                   notFlag = "firstHalfEnd" },
    { from = Phases.SECOND_HALF_IN_PROGRESS,            to = Phases.SECOND_HALF_END,                    flag = "secondHalfEnd",          val = 1 },
    { from = Phases.SECOND_HALF_END,                    to = Phases.SECOND_HALF_INTERVAL,               interval = true },
    { from = Phases.SECOND_HALF_INTERVAL,               to = Phases.EXTRA_TIME_FIRST_HALF_START,        interval = false,                notFlag = "secondHalfEnd" },

    -- Extra Time 1st Half
    { from = Phases.EXTRA_TIME_FIRST_HALF_START,        to = Phases.EXTRA_TIME_FIRST_HALF_IN_PROGRESS,  active = true,                   notFlag = "secondHalfEnd" },
    { from = Phases.EXTRA_TIME_FIRST_HALF_IN_PROGRESS,  to = Phases.EXTRA_TIME_FIRST_HALF_END,          flag = "extraTimeFirstHalfEnd",  val = 1 },
    { from = Phases.EXTRA_TIME_FIRST_HALF_END,          to = Phases.EXTRA_TIME_FIRST_HALF_INTERVAL,     interval = true },
    { from = Phases.EXTRA_TIME_FIRST_HALF_INTERVAL,     to = Phases.EXTRA_TIME_SECOND_HALF_START,       interval = false,                notFlag = "extraTimeFirstHalfEnd" },
    -- Extra Time 2nd Half
    { from = Phases.EXTRA_TIME_SECOND_HALF_START,       to = Phases.EXTRA_TIME_SECOND_HALF_IN_PROGRESS, active = true,                   notFlag = "extraTimeFirstHalfEnd" },
    { from = Phases.EXTRA_TIME_SECOND_HALF_IN_PROGRESS, to = Phases.EXTRA_TIME_SECOND_HALF_END,         flag = "extraTimeSecondHalfEnd", val = 1 },
    { from = Phases.EXTRA_TIME_SECOND_HALF_END,         to = Phases.EXTRA_TIME_SECOND_HALF_INTERVAL,    interval = true },
    { from = Phases.EXTRA_TIME_SECOND_HALF_INTERVAL,    to = Phases.PENALTY_SHOOTOUT_START,             interval = false,                notFlag = "extraTimeSecondHalfEnd" },
    -- Penalty Shootout
    { from = Phases.PENALTY_SHOOTOUT_START,             to = Phases.PENALTY_SHOOTOUT_IN_PROGRESS,       active = true,                   notFlag = "extraTimeSecondHalfEnd" },
    { from = Phases.PENALTY_SHOOTOUT_IN_PROGRESS,       to = Phases.PENALTY_SHOOTOUT_END,               flag = "penaltyShootoutEnd",     val = 1 },
}

---Evaluates reset conditions and advances self.phase according to TRANSITIONS.
function MatchStateReader:updatePhase()
    if self:handleMatchReset() then
        return
    end
    -- 1. Only advance from PRE_MATCH to MATCH_START when the pre-match formation menu opens (pes6.exe+A8634C == 1)
    if self.phase == Phases.PRE_MATCH then
        if self.preMatchMenuState == 1 then
            self.phase = Phases.MATCH_START
        end
        return
    end
    -- 2. Once validated in MATCH_START, move to FIRST_HALF_START as soon as the stadium/match loads (inMatch == 1)
    if self.phase == Phases.MATCH_START and self.inMatch == 1 and not self.isMatchActive then
        self.phase = Phases.FIRST_HALF_START
        return
    end
    for _, rule in ipairs(TRANSITIONS) do
        if self.phase == rule.from and self:canTransition(rule) then
            self.phase = rule.to
            return
        end
    end
end

---Resets self.phase back to PRE_MATCH when exiting a match or after full-time concludes.
---@return boolean resetApplied true if a phase reset occurred.
function MatchStateReader:handleMatchReset()
    -- Do not reset back to PRE_MATCH while loading the stadium right after confirming MATCH_START
    local isOutOfMatch = (
        self.inMatch == 0
        and self.periodIndicator == 0
        and self.preMatchMenuState == 0
        and self.phase ~= Phases.MATCH_START
    )
    if isOutOfMatch then
        self.phase = Phases.PRE_MATCH
        return true
    end
    local isLastPhase = (self.phase == Phases.SECOND_HALF_END or
        self.phase == Phases.EXTRA_TIME_SECOND_HALF_END or
        self.phase == Phases.PENALTY_SHOOTOUT_END or
        self.phase == Phases.SECOND_HALF_IN_PROGRESS or
        self.phase == Phases.EXTRA_TIME_SECOND_HALF_IN_PROGRESS or
        self.phase == Phases.PENALTY_SHOOTOUT_IN_PROGRESS)
    if self.fullTime == 1 and isLastPhase then
        self.phase = Phases.PRE_MATCH
        return true
    end
    return false
end

---Evaluates whether all conditions of a given transition rule are satisfied.
---@param rule table Transition rule entry from TRANSITIONS.
---@return boolean allowed true if the transition is permitted.
function MatchStateReader:canTransition(rule)
    if rule.flag and self[rule.flag] ~= rule.val then
        return false
    end
    if rule.notFlag and self[rule.notFlag] == 1 then
        return false
    end
    if rule.interval ~= nil and self.isInterval ~= rule.interval then
        return false
    end
    if rule.active then
        if self.isInterval or not self.isMatchActive then
            return false
        end
    end
    return true
end

---@see Root.getSimpleName
function MatchStateReader:getSimpleName()
    return "MatchStateReader"
end

return MatchStateReader
end

package.preload["MatchTeams"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")
local Substitutions = require("Substitutions")

---@class TeamMatchData
---@field name string Clean null-terminated team name read from memory.
---@field startingLineup integer[] Array of 11 starting team-relative player IDs (`0`–`31`) for the team.

---@class MatchTeams : Data
---@field home TeamMatchData Home team metadata and starting lineup.
---@field away TeamMatchData Away team metadata and starting lineup.
---Reads and stores home and away team names along with their starting 11 lineups from game memory.
local MatchTeams = {
    home = { name = "", startingLineup = {} },
    away = { name = "", startingLineup = {} }
}
MatchTeams.__index = MatchTeams

setmetatable(MatchTeams, { __index = Data })

-- Direct memory addresses (no pointerOffsets)
local HOME_NAME_ADDR = Address:create("pes6.exe+CD3C16", { 0 }, { 1 })
local AWAY_NAME_ADDR = Address:create("pes6.exe+CD6E3E", { 0 }, { 1 })

---@see Data.setData
function MatchTeams:setData()
    Substitutions:setData()

    self.home = self:getTeamData("home")
    self.away = self:getTeamData("away")
end

---@see Root.getSimpleName
function MatchTeams:getSimpleName()
    return "MatchTeams"
end

---Reads and trims a null-terminated team name string (up to 20 bytes) from the given `Address`.
---@param addrObj Address Target `Address` instance pointing to the team name buffer.
---@return string cleanName Trimmed team name, or `""` if unreadable.
function MatchTeams:readTeamName(addrObj)
    local rawName = readString(addrObj.address, 20) or ""
    return rawName:match("^([^%z]+)") or ""
end

---Extracts the 11 starting lineup team-relative player IDs (`0`–`31`) relative to the team's substitutions list base address (`-75` bytes).
---@param side "home"|"away" Team side identifier.
---@return integer[] lineup Array of 11 starting player IDs, or `{}` if the substitutions address is unavailable.
function MatchTeams:getStartingLineup(side)
    local subsBaseAddress = nil

    if side == "home" and Substitutions.home and Substitutions.home.listAddress then
        subsBaseAddress = Substitutions.home.listAddress.address
    elseif side == "away" and Substitutions.away and Substitutions.away.listAddress then
        subsBaseAddress = Substitutions.away.listAddress.address
    end

    if not subsBaseAddress then
        return {}
    end

    local lineupAddress = Address.add(subsBaseAddress, -75)
    return self:getArrayFromAddress(lineupAddress, 11, 1, 1)
end

---Builds the complete team data table (`name` and `startingLineup`) for the specified side.
---@param side "home"|"away" Team side identifier.
---@return TeamMatchData teamData Populated team information structure.
function MatchTeams:getTeamData(side)
    local nameAddr = (side == "away") and AWAY_NAME_ADDR or HOME_NAME_ADDR

    return {
        name           = self:readTeamName(nameAddr),
        startingLineup = self:getStartingLineup(side)
    }
end

return MatchTeams
end

package.preload["Antecedent"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")
local AntecedentRecord = require("AntecedentRecord")

---@class Antecedent : Data
---@field address Address Memory address wrapper pointing to the match events counter (`+0`) and event array (`+1`).
---@field total integer Total number of recorded match events in the current match.
---@field records AntecedentRecord[] Chronological list of match event records.
---Reads the chronological match events ("Antecedentes" / Match Highlights) shown during halftime and full-time intervals in PES 6.
local Antecedent = {}
Antecedent.__index = Antecedent

setmetatable(Antecedent, { __index = Data })

Antecedent.address = Address:new({
    address = "010D0691",
    typeValue = { 1, 1 },
    offset = { 0, 1 }
})

---@see Data.setData
function Antecedent:setData()
    self.total = self:getTotal()
    self.records = self:getRecords()
end

---@see Root.getSimpleName
function Antecedent:getSimpleName()
    return "Antecedent"
end

---Reads the raw 3-byte event rows starting at offset `+1` (`010D0692`) and maps each entry into an `AntecedentRecord` instance.
---@return AntecedentRecord[] records List of structured match event records.
function Antecedent:getRecords()
    local address = self.address:addOffsetToAddress(2)

    if not address then
        return {}
    end

    local total = self:getTotal()
    local rawRows = self:getDoubleArrayFromAddress(address, total, 3, 1, 3)

    local records = {}
    for _, row in ipairs(rawRows) do
        table.insert(records, AntecedentRecord:new({
            minute = row[1],
            messageId = row[2],
            playerId = row[3]
        }))
    end

    return records
end

---Reads the total count of recorded match events from offset `+0` (`010D0691`).
---@return integer total Number of events currently stored in the table.
function Antecedent:getTotal()
    return self.address:readFieldByIndex(1)
end

return Antecedent
end

package.preload["AntecedentRecord"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class AntecedentRecord : Data
---@field minute integer Raw minute byte (`0–255`). Bits `0–6` (`value & 0x7F`) hold the base minute; if the most significant bit (`0x80` / `128`) is `1`, the event occurred during added/stoppage time.
---@field messageId integer Numeric code representing a specific match event message (goal, assist, yellow/red card, substitution, etc.).
---@field playerId integer Raw player identifier byte (`0–255`). Bits `0–6` (`value & 0x7F`) hold the player ID; the most significant bit (`0x80` / `128`) indicates team side (`0` = home team, `1` = away team).
---Represents a single chronological match event entry from PES 6's match highlights ("Antecedentes") table.
local AntecedentRecord = {}
AntecedentRecord.__index = AntecedentRecord

setmetatable(AntecedentRecord, { __index = Data })

---Creates a new `AntecedentRecord` instance from a raw 3-byte row.
---@param o? table Optional initial table containing `minute`, `messageId`, and `playerId`.
---@return AntecedentRecord
function AntecedentRecord:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Root.getSimpleName
function AntecedentRecord:getSimpleName()
    return "AntecedentRecord"
end

return AntecedentRecord

end

package.preload["CardRegistration"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")
local TeamCardList = require("TeamCardList")

---@class CardRegistration : Data
---@field home TeamCardList Disciplinary card records (yellow, second yellow, and straight red cards) for the home team.
---@field away TeamCardList Disciplinary card records (yellow, second yellow, and straight red cards) for the away team.
---Aggregates match disciplinary card lists for both home and away teams in PES 6.
local CardRegistration = {}
CardRegistration.__index = CardRegistration

setmetatable(CardRegistration, { __index = Data })

CardRegistration.home = Address:build(TeamCardList, "010D07C0", { -2 }, { 1 })
CardRegistration.away = Address:build(TeamCardList, "010D0824", { -101 }, { 1 })

---@see Data.setData
function CardRegistration:setData()
    if self.home then
        self.home:setData()
    end

    if self.away then
        self.away:setData()
    end
end

---@see Root.getSimpleName
function CardRegistration:getSimpleName()
    return "CardRegistration"
end

return CardRegistration
end

package.preload["Goalscorers"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")
local TeamGoalscorerList = require("TeamGoalscorerList")

---@class Goalscorers : Data
---@field home TeamGoalscorerList Goalscorers and goal timestamps for the home team.
---@field away TeamGoalscorerList Goalscorers and goal timestamps for the away team.
---Aggregates goalscorer lists for both home and away teams in PES 6.
local Goalscorers = {}
Goalscorers.__index = Goalscorers

setmetatable(Goalscorers, { __index = Data })

Goalscorers.home = Address:build(TeamGoalscorerList, "010D04E1", { -38, 0, 36, 72 }, { 1, 1, 1, 1 })
Goalscorers.away = Address:build(TeamGoalscorerList, "010D04F3", { -55, 0, 36, 234 }, { 1, 1, 1, 1 })

---@see Data.setData
function Goalscorers:setData()
    if self.home then
        self.home:setData()
    end

    if self.away then
        self.away:setData()
    end
end

---@see Root.getSimpleName
function Goalscorers:getSimpleName()
    return "Goalscorers"
end

return Goalscorers
end

package.preload["MatchCornerKick"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchCornerKick : Data
---@field address Address Memory address wrapper pointing to the corner kick statistics struct.
---@field cornerKickTotal integer Total corner kicks taken.
---@field cornerKickLeft integer Corner kicks taken from the left side.
---@field cornerKickRight integer Corner kicks taken from the right side.
---Represents team-level corner kick statistics (total, left, and right) in PES 6.
local MatchCornerKick = {}
MatchCornerKick.__index = MatchCornerKick

setmetatable(MatchCornerKick, { __index = Data })

---Creates a new `MatchCornerKick` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchCornerKick
function MatchCornerKick:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchCornerKick:setData()
    self.cornerKickTotal = self:getCornerKickTotal()
    self.cornerKickLeft = self:getCornerKickLeft()
    self.cornerKickRight = self:getCornerKickRight()
end

---@see Root.getSimpleName
function MatchCornerKick:getSimpleName()
    return "MatchCornerKick"
end

---Reads total corner kicks taken (field index 1).
---@return integer
function MatchCornerKick:getCornerKickTotal()
    return self.address:readFieldByIndex(1)
end

---Reads corner kicks taken from the left side (field index 2).
---@return integer
function MatchCornerKick:getCornerKickLeft()
    return self.address:readFieldByIndex(2)
end

---Reads corner kicks taken from the right side (field index 3).
---@return integer
function MatchCornerKick:getCornerKickRight()
    return self.address:readFieldByIndex(3)
end

return MatchCornerKick
end

package.preload["MatchDetails"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Antecedent = require("Antecedent")
local Goalscorers = require("Goalscorers")
local PossessionHistory = require("PossessionHistory")
local ShotsOnGoal = require("ShotsOnGoal")
local Substitutions = require("Substitutions")
local MatchResultsHome = require("MatchResultsHome")
local MatchResultsAway = require("MatchResultsAway")
local CardRegistration = require("CardRegistration")

---@class MatchDetails : Data
---@field antecedent Antecedent Chronological match highlights/events ("Antecedentes") shown during halftime and full-time intervals.
---@field goalscorers Goalscorers Home and away goalscorers with goal counts and timestamps.
---@field possessionHistory PossessionHistory Team ball possession percentages, 6-lane interval timelines, and 48-zone spatial distribution.
---@field shotsOnGoal ShotsOnGoal Detailed play-by-play shot sequences and buildup coordinates for both teams.
---@field substitutions Substitutions Home and away substitution records (`playerInId`, `playerOutId`, and `minute`).
---@field matchResultsHome MatchResultsHome Detailed match statistics and heatmaps for the home team.
---@field matchResultsAway MatchResultsAway Detailed match statistics and heatmaps for the away team.
---@field cardRegistration CardRegistration Home and away disciplinary card logs (yellow, second yellow, and straight red cards).
---Aggregates all detailed match events, timelines, heatmaps, and team breakdowns in PES 6.
local MatchDetails = {}
MatchDetails.__index = MatchDetails

setmetatable(MatchDetails, { __index = Data })

MatchDetails.antecedent = Antecedent
MatchDetails.goalscorers = Goalscorers
MatchDetails.possessionHistory = PossessionHistory
MatchDetails.shotsOnGoal = ShotsOnGoal
MatchDetails.substitutions = Substitutions
MatchDetails.matchResultsHome = MatchResultsHome
MatchDetails.matchResultsAway = MatchResultsAway
MatchDetails.cardRegistration = CardRegistration

---@see Data.setData
function MatchDetails:setData()
    self:updateData()
end

---@see Root.getSimpleName
function MatchDetails:getSimpleName()
    return "MatchDetails"
end

return MatchDetails
end

package.preload["MatchDribbling"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchDribbling : Data
---@field address Address Memory address wrapper pointing to the team's dribbling statistics struct.
---@field number integer Total number of dribbles performed by the team.
---@field distanceTraveled number Total distance traveled while dribbling the ball (in meters).
---Represents team-level dribbling statistics (dribble count and distance covered) in PES 6.
local MatchDribbling = {}
MatchDribbling.__index = MatchDribbling

setmetatable(MatchDribbling, { __index = Data })

---Creates a new `MatchDribbling` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchDribbling
function MatchDribbling:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchDribbling:setData()
    self.number = self:getNumber()
    self.distanceTraveled = self:getDistanceTraveled()
end

---@see Root.getSimpleName
function MatchDribbling:getSimpleName()
    return "MatchDribbling"
end

---Reads total number of dribbles performed by the team (field index 1).
---@return integer
function MatchDribbling:getNumber()
    return self.address:readFieldByIndex(1)
end

---Reads total distance covered while dribbling (field index 2).
---@return number
function MatchDribbling:getDistanceTraveled()
    return self.address:readFieldByIndex(2)
end

return MatchDribbling
end

package.preload["MatchFoulKicks"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchFoulKicks : Data
---@field address Address Memory address wrapper pointing to the team's free kick statistics struct.
---@field numberOfFoulKick integer Total free kicks awarded to the team.
---@field directFoulKick integer Direct free kicks taken by the team.
---@field pass integer Free kicks played as a pass.
---@field shotsOnGoal integer Free kicks resulting in a shot on target.
---@field indirectFoulKick integer Indirect free kicks taken by the team.
---Represents team-level free kick statistics (total, direct, indirect, passes, and shots on goal) in PES 6.
local MatchFoulKicks = {}
MatchFoulKicks.__index = MatchFoulKicks

setmetatable(MatchFoulKicks, { __index = Data })

---Creates a new `MatchFoulKicks` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchFoulKicks
function MatchFoulKicks:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchFoulKicks:setData()
    self.numberOfFoulKick = self:getNumberOfFoulKick()
    self.directFoulKick = self:getDirectFoulKick()
    self.pass = self:getPass()
    self.shotsOnGoal = self:getShotsOnGoal()
    self.indirectFoulKick = self:getIndirectFoulKick()
end

---@see Root.getSimpleName
function MatchFoulKicks:getSimpleName()
    return "MatchFoulKicks"
end

---Reads total free kicks awarded to the team (field index 1).
---@return integer
function MatchFoulKicks:getNumberOfFoulKick()
    return self.address:readFieldByIndex(1)
end

---Reads direct free kicks taken by the team (field index 2).
---@return integer
function MatchFoulKicks:getDirectFoulKick()
    return self.address:readFieldByIndex(2)
end

---Reads free kicks played as a pass (field index 3).
---@return integer
function MatchFoulKicks:getPass()
    return self.address:readFieldByIndex(3)
end

---Reads free kicks resulting in a shot on target (field index 4).
---@return integer
function MatchFoulKicks:getShotsOnGoal()
    return self.address:readFieldByIndex(4)
end

---Reads indirect free kicks taken by the team (field index 5).
---@return integer
function MatchFoulKicks:getIndirectFoulKick()
    return self.address:readFieldByIndex(5)
end

return MatchFoulKicks
end

package.preload["MatchFouls"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchFouls : Data
---@field address Address Memory address wrapper pointing to the team's fouls and disciplinary statistics struct.
---@field fouls integer Total fouls committed by the team.
---@field directFouls integer Fouls committed resulting in a direct free kick.
---@field indirectFouls integer Fouls committed resulting in an indirect free kick.
---@field offside integer Total offside calls against the team (decoded via `readBaseValueIgnoringParity2` at field index 4).
---@field yellowCards integer Total yellow cards received by the team (decoded via `readBaseValueIgnoringParity8` at field index 5).
---@field redCards integer Total red cards received by the team (extracted via modulo `8` from field index 5).
---Represents team-level fouls, offsides, and disciplinary card statistics in PES 6.
local MatchFouls = {}
MatchFouls.__index = MatchFouls

setmetatable(MatchFouls, { __index = Data })

---Creates a new `MatchFouls` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchFouls
function MatchFouls:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchFouls:setData()
    self.fouls = self:getFouls()
    self.directFouls = self:getDirectFouls()
    self.indirectFouls = self:getIndirectFouls()
    self.offside = self:getOffside()
    self.yellowCards = self:getYellowCards()
    self.redCards = self:getRedCards()
end

---@see Root.getSimpleName
function MatchFouls:getSimpleName()
    return "MatchFouls"
end

---Reads total fouls committed by the team (field index 1).
---@return integer
function MatchFouls:getFouls()
    return self.address:readFieldByIndex(1)
end

---Reads fouls resulting in a direct free kick (field index 2).
---@return integer
function MatchFouls:getDirectFouls()
    return self.address:readFieldByIndex(2)
end

---Reads fouls resulting in an indirect free kick (field index 3).
---@return integer
function MatchFouls:getIndirectFouls()
    return self.address:readFieldByIndex(3)
end

---Reads offside calls against the team from field index 4 (ignoring parity bit 2).
---@return integer
function MatchFouls:getOffside()
    return self:readBaseValueIgnoringParity2(4)
end

---Reads yellow cards received by the team from field index 5 (upper bits ignoring red card remainder mod 8).
---@return integer
function MatchFouls:getYellowCards()
    return self:readBaseValueIgnoringParity8(5)
end

---Reads red cards received by the team from the lower 3 bits (`% 8`) of field index 5.
---@return integer
function MatchFouls:getRedCards()
    return self.address:readFieldByIndex(5) % 8
end

return MatchFouls
end

package.preload["MatchHeatmaps"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")
local Math = require("Math")
local MatchIntervalHeatmaps = require("MatchIntervalHeatmaps")
local MatchTacticalHeatmaps = require("MatchTacticalHeatmaps")

---@class MatchHeatmaps : Data
---@field address Address Memory address wrapper pointing to the team's tactical and interval heatmap offsets.
---@field matchTactical MatchTacticalHeatmaps Tactical heatmaps (18-zone offensive/defensive grids) and set-piece trajectory arrows (throw-ins, free kicks).
---@field matchInterval MatchIntervalHeatmaps 48-zone full-pitch heatmaps segmented across 10 match time intervals.
---Aggregates tactical positional heatmaps and interval-based pitch heatmaps for a single team in PES 6.
local MatchHeatmaps = {}
MatchHeatmaps.__index = MatchHeatmaps

setmetatable(MatchHeatmaps, { __index = Data })

---Creates a new `MatchHeatmaps` instance, initializing its tactical and interval sub-schemas
---and automatically resolving home/away pointer offsets based on memory layout (`> 0x10D0DF0`).
---@param o? table Optional initial table containing `address`.
---@return MatchHeatmaps
function MatchHeatmaps:new(o)
    o = o or {}
    setmetatable(o, self)

    local tacticalBase = o.address:addOffsetToAddress(1) or "0"
    local isAway = (tonumber(tacticalBase, 16) or 0) > 0x10D0DF0

    o.matchTactical = MatchTacticalHeatmaps:new({
        address           = Address:create(tacticalBase, { 0, 18 }),
        throwInCountAddr  = Address:create("pes6.exe+CD31D8", { 0 }, { 3 }, nil, isAway and { "10" } or { "0" }),
        throwInArrayAddr  = Address:create("pes6.exe+CD31D8", nil, nil, nil, isAway and { "14", "0" } or { "4", "0" }),
        freeKickCountAddr = Address:create("pes6.exe+CD31D8", { 0 }, { 3 }, nil, isAway and { "18" } or { "8" }),
        freeKickArrayAddr = Address:create("pes6.exe+CD31D8", nil, nil, nil, isAway and { "1C", "0" } or { "C", "0" })
    })

    local intervalBase = o.address:addOffsetToAddress(2) or "0"
    o.matchInterval = Address:build(MatchIntervalHeatmaps, intervalBase, Math.multiples(96, 10))

    return o
end

---@see Data.setData
function MatchHeatmaps:setData()
    if self.matchTactical then
        self.matchTactical:setData()
    end
    if self.matchInterval then
        self.matchInterval:setData()
    end
end

---@see Root.getSimpleName
function MatchHeatmaps:getSimpleName()
    return "MatchHeatmaps"
end

return MatchHeatmaps
end

package.preload["MatchIntervalHeatmaps"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchIntervalHeatmaps : Data
---@field address Address Memory address wrapper pointing to the team's interval heatmap grid arrays.
---@field interval0to15 integer[] 48-zone full-pitch heatmap values (24 zones per half) for minutes 0–15.
---@field interval15to30 integer[] 48-zone full-pitch heatmap values (24 zones per half) for minutes 15–30.
---@field interval30to45 integer[] 48-zone full-pitch heatmap values (24 zones per half) for minutes 30–45 (including first-half stoppage time).
---@field interval45to60 integer[] 48-zone full-pitch heatmap values (24 zones per half) for minutes 45–60.
---@field interval60to75 integer[] 48-zone full-pitch heatmap values (24 zones per half) for minutes 60–75.
---@field interval75to90 integer[] 48-zone full-pitch heatmap values (24 zones per half) for minutes 75–90 (including second-half stoppage time).
---@field interval0to45 integer[] 48-zone full-pitch aggregated heatmap values (24 zones per half) for the entire first half (minutes 0–45).
---@field interval45to90 integer[] 48-zone full-pitch aggregated heatmap values (24 zones per half) for the entire second half (minutes 45–90).
---@field interval90to105 integer[] 48-zone full-pitch heatmap values (24 zones per half) for the first period of extra time (minutes 90–105).
---@field interval105to120 integer[] 48-zone full-pitch heatmap values (24 zones per half) for the second period of extra time (minutes 105–120).
---Represents team-level 48-zone full-pitch heatmaps (24 zones per half) segmented by match time intervals in PES 6.
local MatchIntervalHeatmaps = {}
MatchIntervalHeatmaps.__index = MatchIntervalHeatmaps

setmetatable(MatchIntervalHeatmaps, { __index = Data })

---Creates a new `MatchIntervalHeatmaps` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchIntervalHeatmaps
function MatchIntervalHeatmaps:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchIntervalHeatmaps:setData()
    self.interval0to15 = self:getInterval0to15()
    self.interval15to30 = self:getInterval15to30()
    self.interval30to45 = self:getInterval30to45()
    self.interval45to60 = self:getInterval45to60()
    self.interval60to75 = self:getInterval60to75()
    self.interval75to90 = self:getInterval75to90()
    self.interval0to45 = self:getInterval0to45()
    self.interval45to90 = self:getInterval45to90()
    self.interval90to105 = self:getInterval90to105()
    self.interval105to120 = self:getInterval105to120()
end

---@see Root.getSimpleName
function MatchIntervalHeatmaps:getSimpleName()
    return "MatchIntervalHeatmaps"
end

---Reads the 48-zone heatmap array for minutes 0–15 (field index 1).
---@return integer[]
function MatchIntervalHeatmaps:getInterval0to15()
    local address = self.address:addOffsetToAddress(1)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 48, 2, 1)
end

---Reads the 48-zone heatmap array for minutes 15–30 (field index 2).
---@return integer[]
function MatchIntervalHeatmaps:getInterval15to30()
    local address = self.address:addOffsetToAddress(2)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 48, 2, 1)
end

---Reads the 48-zone heatmap array for minutes 30–45 (field index 3).
---@return integer[]
function MatchIntervalHeatmaps:getInterval30to45()
    local address = self.address:addOffsetToAddress(3)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 48, 2, 1)
end

---Reads the 48-zone heatmap array for minutes 45–60 (field index 4).
---@return integer[]
function MatchIntervalHeatmaps:getInterval45to60()
    local address = self.address:addOffsetToAddress(4)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 48, 2, 1)
end

---Reads the 48-zone heatmap array for minutes 60–75 (field index 5).
---@return integer[]
function MatchIntervalHeatmaps:getInterval60to75()
    local address = self.address:addOffsetToAddress(5)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 48, 2, 1)
end

---Reads the 48-zone heatmap array for minutes 75–90 (field index 6).
---@return integer[]
function MatchIntervalHeatmaps:getInterval75to90()
    local address = self.address:addOffsetToAddress(6)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 48, 2, 1)
end

---Reads the 48-zone heatmap array for the full first half, minutes 0–45 (field index 7).
---@return integer[]
function MatchIntervalHeatmaps:getInterval0to45()
    local address = self.address:addOffsetToAddress(7)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 48, 2, 1)
end

---Reads the 48-zone heatmap array for the full second half, minutes 45–90 (field index 8).
---@return integer[]
function MatchIntervalHeatmaps:getInterval45to90()
    local address = self.address:addOffsetToAddress(8)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 48, 2, 1)
end

---Reads the 48-zone heatmap array for the first extra-time period, minutes 90–105 (field index 9).
---@return integer[]
function MatchIntervalHeatmaps:getInterval90to105()
    local address = self.address:addOffsetToAddress(9)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 48, 2, 1)
end

---Reads the 48-zone heatmap array for the second extra-time period, minutes 105–120 (field index 10).
---@return integer[]
function MatchIntervalHeatmaps:getInterval105to120()
    local address = self.address:addOffsetToAddress(10)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 48, 2, 1)
end

return MatchIntervalHeatmaps
end

package.preload["MatchPass"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPass : Data
---@field address Address Memory address wrapper pointing to the team's passing statistics struct.
---@field passes integer Total passes attempted by the team.
---@field crossPasses integer Total crosses attempted by the team.
---@field successes integer Total completed passes by the team.
---Represents team-level passing statistics (total passes, crosses, and completed passes) in PES 6.
local MatchPass = {}
MatchPass.__index = MatchPass

setmetatable(MatchPass, { __index = Data })

---Creates a new `MatchPass` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPass
function MatchPass:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPass:setData()
    self.passes = self:getPasses()
    self.crossPasses = self:getCrossPasses()
    self.successes = self:getSuccesses()
end

---@see Root.getSimpleName
function MatchPass:getSimpleName()
    return "MatchPass"
end

---Reads total passes attempted by the team (field index 1).
---@return integer
function MatchPass:getPasses()
    return self.address:readFieldByIndex(1)
end

---Reads total crosses attempted by the team (field index 2).
---@return integer
function MatchPass:getCrossPasses()
    return self.address:readFieldByIndex(2)
end

---Reads total completed passes by the team (field index 3).
---@return integer
function MatchPass:getSuccesses()
    return self.address:readFieldByIndex(3)
end

return MatchPass
end

package.preload["MatchPassesCut"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPassesCut : Data
---@field address Address Memory address wrapper pointing to the team's interceptions statistics struct.
---@field numberOfPassesCut integer Total opponent passes intercepted by the team.
---Represents team-level pass interception statistics in PES 6.
local MatchPassesCut = {}
MatchPassesCut.__index = MatchPassesCut

setmetatable(MatchPassesCut, { __index = Data })

---Creates a new `MatchPassesCut` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPassesCut
function MatchPassesCut:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPassesCut:setData()
    self.numberOfPassesCut = self:getNumberOfPassesCut()
end

---@see Root.getSimpleName
function MatchPassesCut:getSimpleName()
    return "MatchPassesCut"
end

---Reads total opponent passes intercepted by the team (field index 1).
---@return integer
function MatchPassesCut:getNumberOfPassesCut()
    return self.address:readFieldByIndex(1)
end

return MatchPassesCut
end

package.preload["MatchPossessionZone"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPossessionZone : Data
---@field address Address Memory address wrapper pointing to the team's possession zone counter.
---@field number integer Ball possession count/touches recorded in a specific pitch zone for the team.
---Represents team-level ball possession count within a pitch zone in PES 6.
local MatchPossessionZone = {}
MatchPossessionZone.__index = MatchPossessionZone

setmetatable(MatchPossessionZone, { __index = Data })

---Creates a new `MatchPossessionZone` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPossessionZone
function MatchPossessionZone:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPossessionZone:setData()
    self.number = self:getNumber()
end

---@see Root.getSimpleName
function MatchPossessionZone:getSimpleName()
    return "MatchPossessionZone"
end

---Reads the possession count recorded for the zone (field index 1).
---@return integer
function MatchPossessionZone:getNumber()
    return self.address:readFieldByIndex(1)
end

return MatchPossessionZone
end

package.preload["MatchResultsAway"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local MatchStats = require("MatchStats")

---@class MatchResultsAway : Data
---@field matchStats MatchStats Detailed match statistics and heatmaps for the away team (`baseAddress = "010D0D8C"`).
---Static entry point representing the away team's "Match Results" ("Resultados del partido - Visitante") statistics menu in PES 6.
MatchResultsAway = {}
MatchResultsAway.__index = MatchResultsAway

setmetatable(MatchResultsAway, { __index = Data })

MatchResultsAway.matchStats = MatchStats:new({ baseAddress = "010D0D8C", side = "away" })

---@see Data.setData
function MatchResultsAway:setData()
    if self.matchStats then
        self.matchStats:setData()
    end
end

---@see Root.getSimpleName
function MatchResultsAway:getSimpleName()
    return "MatchResultsAway"
end

return MatchResultsAway
end

package.preload["MatchResultsHome"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local MatchStats = require("MatchStats")

---@class MatchResultsHome : Data
---@field matchStats MatchStats Detailed match statistics and heatmaps for the home team (`baseAddress = "010D0D50"`).
---Static entry point representing the home team's "Match Results" ("Resultados del partido - Local") statistics menu in PES 6.
MatchResultsHome = {}
MatchResultsHome.__index = MatchResultsHome

setmetatable(MatchResultsHome, { __index = Data })

MatchResultsHome.matchStats = MatchStats:new({ baseAddress = "010D0D50", side = "home" })

---@see Data.setData
function MatchResultsHome:setData()
    if self.matchStats then
        self.matchStats:setData()
    end
end

---@see Root.getSimpleName
function MatchResultsHome:getSimpleName()
    return "MatchResultsHome"
end

return MatchResultsHome
end

package.preload["MatchScoreBoard"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchScoreBoard : Data
---@field address Address Memory address wrapper pointing to the team's scoring breakdown struct.
---@field goals integer Total goals scored by the team.
---@field penalties integer Goals scored from penalty kicks.
---@field foulKick integer Goals scored directly from free kicks.
---@field assists integer Total goal assists recorded for the team.
---Represents team-level scoring and assist breakdown statistics in PES 6.
local MatchScoreBoard = {}
MatchScoreBoard.__index = MatchScoreBoard

setmetatable(MatchScoreBoard, { __index = Data })

---Creates a new `MatchScoreBoard` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchScoreBoard
function MatchScoreBoard:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchScoreBoard:setData()
    self.goals = self:getGoals()
    self.penalties = self:getPenalties()
    self.foulKick = self:getFoulKick()
    self.assists = self:getAssists()
end

---@see Root.getSimpleName
function MatchScoreBoard:getSimpleName()
    return "MatchScoreBoard"
end

---Reads total goals scored by the team (field index 1).
---@return integer
function MatchScoreBoard:getGoals()
    return self.address:readFieldByIndex(1)
end

---Reads penalty kick goals scored by the team (field index 2).
---@return integer
function MatchScoreBoard:getPenalties()
    return self.address:readFieldByIndex(2)
end

---Reads direct free kick goals scored by the team (field index 3).
---@return integer
function MatchScoreBoard:getFoulKick()
    return self.address:readFieldByIndex(3)
end

---Reads total assists credited to the team (field index 4).
---@return integer
function MatchScoreBoard:getAssists()
    return self.address:readFieldByIndex(4)
end

return MatchScoreBoard
end

package.preload["MatchShotsOnGoal"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchShotsOnGoal : Data
---@field address Address Memory address wrapper pointing to the team's shooting statistics struct.
---@field shots integer Total shot attempts taken by the team.
---@field shotsOnGoal integer Shots directed on target.
---@field goalkeeperSaves integer Shots saved by the opposing goalkeeper.
---@field inTheArea integer Shots taken from inside the penalty area.
---@field header integer Headed shot attempts.
---@field rightFoot integer Shot attempts taken with the right foot.
---@field leftFoot integer Shot attempts taken with the left foot.
---Represents team-level shooting breakdown statistics (total, on target, saves, box shots, and body part) in PES 6.
local MatchShotsOnGoal = {}
MatchShotsOnGoal.__index = MatchShotsOnGoal

setmetatable(MatchShotsOnGoal, { __index = Data })

---Creates a new `MatchShotsOnGoal` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchShotsOnGoal
function MatchShotsOnGoal:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchShotsOnGoal:setData()
    self.shots = self:getShots()
    self.shotsOnGoal = self:getShotsOnGoal()
    self.goalkeeperSaves = self:getGoalkeeperSaves()
    self.inTheArea = self:getInTheArea()
    self.header = self:getHeader()
    self.rightFoot = self:getRightFoot()
    self.leftFoot = self:getLeftFoot()
end

---@see Root.getSimpleName
function MatchShotsOnGoal:getSimpleName()
    return "MatchShotsOnGoal"
end

---Reads total shots taken by the team (field index 1).
---@return integer
function MatchShotsOnGoal:getShots()
    return self.address:readFieldByIndex(1)
end

---Reads shots on target (field index 2).
---@return integer
function MatchShotsOnGoal:getShotsOnGoal()
    return self.address:readFieldByIndex(2)
end

---Reads opposing goalkeeper saves against the team's shots (field index 3).
---@return integer
function MatchShotsOnGoal:getGoalkeeperSaves()
    return self.address:readFieldByIndex(3)
end

---Reads shots taken from inside the penalty box (field index 4).
---@return integer
function MatchShotsOnGoal:getInTheArea()
    return self.address:readFieldByIndex(4)
end

---Reads headed shots taken by the team (field index 5).
---@return integer
function MatchShotsOnGoal:getHeader()
    return self.address:readFieldByIndex(5)
end

---Reads right-footed shots taken by the team (field index 6).
---@return integer
function MatchShotsOnGoal:getRightFoot()
    return self.address:readFieldByIndex(6)
end

---Reads left-footed shots taken by the team (field index 7).
---@return integer
function MatchShotsOnGoal:getLeftFoot()
    return self.address:readFieldByIndex(7)
end

return MatchShotsOnGoal
end

package.preload["MatchStats"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")
local Math = require("Math")
local MatchHeatmaps = require("MatchHeatmaps")
local MatchCornerKick = require("MatchCornerKick")
local MatchDribbling = require("MatchDribbling")
local MatchFoulKicks = require("MatchFoulKicks")
local MatchFouls = require("MatchFouls")
local MatchPass = require("MatchPass")
local MatchPassesCut = require("MatchPassesCut")
local MatchPossessionZone = require("MatchPossessionZone")
local MatchScoreBoard = require("MatchScoreBoard")
local MatchShotsOnGoal = require("MatchShotsOnGoal")

---@class MatchStats : Data
---@field baseAddress HexAddress Base hexadecimal memory address for the team's detailed match statistics block.
---@field side "home"|"away" Team side identifier used to resolve side-specific heatmap offsets.
---@field matchHeatmaps MatchHeatmaps Interval and tactical pitch heatmaps for the team.
---@field matchCornerKick MatchCornerKick Corner kick statistics (total, left, right).
---@field matchDribbling MatchDribbling Dribbling count and distance covered.
---@field matchFoulKicks MatchFoulKicks Free kick breakdown (total, direct, indirect, passes, shots on goal).
---@field matchFouls MatchFouls Fouls committed, offsides, yellow cards, and red cards.
---@field matchPass MatchPass Passing statistics (total passes, crosses, completed passes).
---@field matchPassesCut MatchPassesCut Opponent passes intercepted.
---@field matchPossessionZone MatchPossessionZone Pitch zone ball possession counter.
---@field matchScoreBoard MatchScoreBoard Scoring and assist breakdown (goals, penalties, free kicks, assists).
---@field matchShotsOnGoal MatchShotsOnGoal Shooting breakdown (total, on target, saves, box shots, body part).
---Aggregates all detailed team-level match statistics sub-modules for a single team (home or away) in PES 6.
local MatchStats = {}
MatchStats.__index = MatchStats

setmetatable(MatchStats, { __index = Data })

---Creates a new `MatchStats` instance and binds all statistical sub-schemas to offsets relative to `o.baseAddress`.
---@param o? table Initial table containing `baseAddress` and `side` (`"home"` or `"away"`).
---@return MatchStats
function MatchStats:new(o)
    o = o or {}
    setmetatable(o, self)

    local offsetsHeatmap = {}

    if o.side == "home" then
        offsetsHeatmap = { 134, 296 }
    elseif o.side == "away" then
        offsetsHeatmap = { 164, 1196 }
    end

    o.matchHeatmaps = Address:build(MatchHeatmaps, o.baseAddress, offsetsHeatmap, nil, 0)
    o.matchCornerKick = Address:build(MatchCornerKick, o.baseAddress, { 0, 2, 1 }, Math.replicate(1, 3), 33)
    o.matchDribbling = Address:build(MatchDribbling, o.baseAddress, { 0, 2 }, { 2, 2 }, 42)
    o.matchFoulKicks = Address:build(MatchFoulKicks, o.baseAddress, Math.multiples(1, 5), Math.replicate(1, 5), 36)
    o.matchFouls = Address:build(MatchFouls, o.baseAddress, Math.multiples(1, 6), Math.replicate(1, 6), 28)
    o.matchPass = Address:build(MatchPass, o.baseAddress, { 0, 4, 2 }, { 2, 1, 2 }, 22)
    o.matchPassesCut = Address:build(MatchPassesCut, o.baseAddress, { 0 }, { 1 }, 27)
    o.matchPossessionZone = Address:build(MatchPossessionZone, o.baseAddress, { 0 }, { 2 }, 0)
    o.matchScoreBoard = Address:build(MatchScoreBoard, o.baseAddress, { 0, 4, 5, 10 }, Math.replicate(1, 4), 2)
    o.matchShotsOnGoal = Address:build(MatchShotsOnGoal, o.baseAddress, Math.multiples(1, 7), Math.replicate(1, 7), 14)

    return o
end

---@see Data.setData
function MatchStats:setData()
    self:updateData()
end

---@see Root.getSimpleName
function MatchStats:getSimpleName()
    return "MatchStats"
end

return MatchStats
end

package.preload["MatchTacticalHeatmaps"] = function(...)
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias

local Data = require("Data")
local Math = require("Math")

---@alias TacticalArrow { startX: number, startY: number, endX: number, endY: number }

---@class MatchTacticalHeatmaps : Data
---@field address Address Memory address wrapper pointing to the team's offensive and defensive zone arrays.
---@field throwInCountAddr Address Pointer address wrapper for the team's throw-in counter.
---@field throwInArrayAddr Address Pointer address wrapper for the team's throw-in arrow coordinate floats (up to 10 visible arrows).
---@field freeKickCountAddr Address Pointer address wrapper for the team's free-kick counter.
---@field freeKickArrayAddr Address Pointer address wrapper for the team's free-kick arrow coordinate floats (up to 10 visible arrows).
---@field offensiveZone integer[] 18-zone array representing ball/attacking activity in the offensive zones.
---@field defensiveZone integer[] 18-zone array representing defensive activity/recoveries in the defensive zones.
---@field throwInCount integer Total number of throw-ins recorded for the team.
---@field freeKickCount integer Total number of free kicks recorded for the team.
---@field throwIn TacticalArrow[] List of up to 10 most recent throw-in trajectory arrows (`{ startX, startY, endX, endY }`).
---@field freeKick TacticalArrow[] List of up to 10 most recent free-kick trajectory arrows (`{ startX, startY, endX, endY }`).
---Represents team-level tactical heatmaps (18-zone offensive/defensive grids and set-piece trajectory arrows) in PES 6.
local MatchTacticalHeatmaps = {}
MatchTacticalHeatmaps.__index = MatchTacticalHeatmaps

setmetatable(MatchTacticalHeatmaps, { __index = Data })

---Creates a new `MatchTacticalHeatmaps` instance.
---@param o? table Optional initial table containing `address` and set-piece pointer `Address` fields.
---@return MatchTacticalHeatmaps
function MatchTacticalHeatmaps:new(o)
    o = o or {}
    setmetatable(o, self)
    return o
end

---@see Data.setData
function MatchTacticalHeatmaps:setData()
    self.throwInCountAddr:refresh()
    self.throwInArrayAddr:refresh()
    self.freeKickCountAddr:refresh()
    self.freeKickArrayAddr:refresh()

    self.offensiveZone = self:getOffensiveZone()
    self.defensiveZone = self:getDefensiveZone()

    -- 1. Primero se ejecutan los getters de contador (preparan offset y typeValue)
    self.throwInCount  = self:getThrowInCount()
    self.freeKickCount = self:getFreeKickCount()

    -- 2. Después se ejecutan los getters de las flechas ya configuradas
    self.throwIn  = self:getThrowIn()
    self.freeKick = self:getFreeKick()
end

---@see Root.getSimpleName
function MatchTacticalHeatmaps:getSimpleName()
    return "MatchTacticalHeatmaps"
end

---Reads the 18-zone offensive activity array (field index 1).
---@return integer[]
function MatchTacticalHeatmaps:getOffensiveZone()
    local address = self.address:addOffsetToAddress(1)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 18, 1, 1)
end

---Reads the 18-zone defensive activity array (field index 2).
---@return integer[]
function MatchTacticalHeatmaps:getDefensiveZone()
    local address = self.address:addOffsetToAddress(2)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 18, 1, 1)
end

---Reads the total set-piece count from `countAddr` and dynamically configures `arrayAddr` offsets and float types for up to 10 visible arrows (`4 floats` per arrow).
---@param countAddr Address Address wrapper holding the total event count.
---@param arrayAddr Address Address wrapper to configure for reading float coordinates.
---@return integer totalCount Total set-piece count read from memory.
function MatchTacticalHeatmaps:prepareArrowsAddress(countAddr, arrayAddr)
    local totalCount = countAddr:readFieldByIndex(1) or 0
    local visibleCount = Math.clamp(totalCount, 0, 10)
    local totalFloats = visibleCount * 4

    arrayAddr.offset = Math.multiples(4, totalFloats)
    arrayAddr.typeValue = Math.replicate(5, totalFloats)

    return totalCount
end

---Reads total throw-ins and prepares `self.throwInArrayAddr` to read arrow coordinates.
---@return integer
function MatchTacticalHeatmaps:getThrowInCount()
    return self:prepareArrowsAddress(self.throwInCountAddr, self.throwInArrayAddr)
end

---Reads total free kicks and prepares `self.freeKickArrayAddr` to read arrow coordinates.
---@return integer
function MatchTacticalHeatmaps:getFreeKickCount()
    return self:prepareArrowsAddress(self.freeKickCountAddr, self.freeKickArrayAddr)
end

---Reads all prepared 4-float trajectory vectors (`startX`, `startY`, `endX`, `endY`) from `arrayAddr`.
---@param arrayAddr Address Configured address wrapper pointing to the float coordinate buffer.
---@return TacticalArrow[] arrows List of arrow coordinate structs.
function MatchTacticalHeatmaps:readPreparedArrows(arrayAddr)
    local arrows = {}
    local visibleCount = #arrayAddr.offset / 4

    for i = 0, visibleCount - 1 do
        local baseIdx = i * 4
        table.insert(arrows, {
            startX = arrayAddr:readFieldByIndex(baseIdx + 1),
            startY = arrayAddr:readFieldByIndex(baseIdx + 2),
            endX   = arrayAddr:readFieldByIndex(baseIdx + 3),
            endY   = arrayAddr:readFieldByIndex(baseIdx + 4)
        })
    end

    return arrows
end

---Reads the list of throw-in trajectory arrows.
---@return TacticalArrow[]
function MatchTacticalHeatmaps:getThrowIn()
    return self:readPreparedArrows(self.throwInArrayAddr)
end

---Reads the list of free-kick trajectory arrows.
---@return TacticalArrow[]
function MatchTacticalHeatmaps:getFreeKick()
    return self:readPreparedArrows(self.freeKickArrayAddr)
end

return MatchTacticalHeatmaps
end

package.preload["PossessionHistory"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")
local TeamPossessionHistory = require("TeamPossessionHistory")
local PossessionHistoryArea = require("PossessionHistoryArea")

---@class PossessionHistory : Data
---@field home TeamPossessionHistory Ball possession percentages and interval timeline history for the home team.
---@field away TeamPossessionHistory Ball possession percentages and interval timeline history for the away team.
---@field area PossessionHistoryArea Spatial 48-zone pitch possession distribution across the 10 match intervals.
---Aggregates team ball possession percentages, interval history, and spatial zone possession for the match in PES 6.
local PossessionHistory = {}
PossessionHistory.__index = PossessionHistory

setmetatable(PossessionHistory, { __index = Data })

PossessionHistory.home = Address:build(TeamPossessionHistory, "010D0888", { 0, 20 }, nil)
PossessionHistory.away = Address:build(TeamPossessionHistory, "010D0892", { 0, 130 }, nil)
PossessionHistory.area = Address:build(PossessionHistoryArea, "010D098C", { 0 }, nil)

PossessionHistory.home.side = "home"
PossessionHistory.away.side = "away"

---@see Data.setData
function PossessionHistory:setData()
    if self.home then
        self.home:setData()
    end

    if self.away then
        self.away:setData()
    end

    if self.area then
        self.area:setData()
    end
end

---@see Root.getSimpleName
function PossessionHistory:getSimpleName()
    return "PossessionHistory"
end

return PossessionHistory
end

package.preload["PossessionHistoryArea"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class PossessionHistoryArea : Data
---@field address Address Memory address wrapper pointing to the 480-element ball possession area buffer.
---@field area integer[] Flat 480-value array representing 48 full-pitch zones (24 per half) across 10 consecutive match intervals (`0–15`, `15–30`, `30–45`, `45–60`, `60–75`, `75–90`, `0–45`, `45–90`, `90–105`, `105–120`).
---Represents spatial ball possession distribution across 48 pitch zones segmented over 10 match intervals in PES 6.
local PossessionHistoryArea = {}
PossessionHistoryArea.__index = PossessionHistoryArea

setmetatable(PossessionHistoryArea, { __index = Data })

---Creates a new `PossessionHistoryArea` instance.
---@param o? table Optional initial table containing `address`.
---@return PossessionHistoryArea
function PossessionHistoryArea:new(o)
    o = o or {}
    setmetatable(o, self)
    return o
end

---@see Data.setData
function PossessionHistoryArea:setData()
    self.area = self:getArea()
end

---@see Root.getSimpleName
function PossessionHistoryArea:getSimpleName()
    return "PossessionHistoryArea"
end

---Reads the 480-value possession zone array (10 intervals × 48 zones, 2 bytes per entry) from field index 1.
---@return integer[]
function PossessionHistoryArea:getArea()
    local address = self.address:addOffsetToAddress(1)
    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 480, 2, 2)
end

return PossessionHistoryArea
end

package.preload["ShotsOnGoal"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")
local TeamShotsOnGoal = require("TeamShotsOnGoal")

---@class ShotsOnGoal : Data
---@field home TeamShotsOnGoal Detailed shot sequences and pitch coordinates for the home team.
---@field away TeamShotsOnGoal Detailed shot sequences and pitch coordinates for the away team.
---Aggregates detailed shot-on-goal play-by-play sequences for both home and away teams in PES 6.
local ShotsOnGoal = {}
ShotsOnGoal.__index = ShotsOnGoal

setmetatable(ShotsOnGoal, { __index = Data })

local shotsCountAddr = Address:create("pes6.exe+CD31F0", { 0 }, { 2 })
local shotsArrayAddr = Address:create("pes6.exe+CD31F4", nil, nil)

ShotsOnGoal.home = TeamShotsOnGoal:new({
    address   = shotsArrayAddr,
    countAddr = shotsCountAddr,
    side      = "home"
})

ShotsOnGoal.away = TeamShotsOnGoal:new({
    address   = shotsArrayAddr,
    countAddr = shotsCountAddr,
    side      = "away"
})

---@see Data.setData
function ShotsOnGoal:setData()
    if self.home then
        self.home:setData()
    end

    if self.away then
        self.away:setData()
    end
end

---@see Root.getSimpleName
function ShotsOnGoal:getSimpleName()
    return "ShotsOnGoal"
end

return ShotsOnGoal
end

package.preload["Substitutions"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local TeamSubstitutionsList = require("TeamSubstitutionsList")

---@class Substitutions : Data
---@field home TeamSubstitutionsList Substitution records for the home team.
---@field away TeamSubstitutionsList Substitution records for the away team.
---Aggregates substitution histories for both home and away teams in PES 6.
local Substitutions = {}
Substitutions.__index = Substitutions

setmetatable(Substitutions, { __index = Data })

Substitutions.home = TeamSubstitutionsList:new("03BE0A78", "03BE1632")
Substitutions.away = TeamSubstitutionsList:new("03BE0A79", "03BE16BD")

---@see Data.setData
function Substitutions:setData()
    if self.home then
        self.home:setData()
    end

    if self.away then
        self.away:setData()
    end
end

---@see Root.getSimpleName
function Substitutions:getSimpleName()
    return "Substitutions"
end

return Substitutions
end

package.preload["TeamCardList"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local TeamCardListItem = require("TeamCardListItem")

---@class TeamCardList : Data
---@field address Address Memory address wrapper pointing to the team's disciplinary cards struct.
---@field totalCards integer Total number of yellow and red cards received by the team.
---@field cards integer[][] Raw 2D array of 3-byte card entries (`{ minute, card, player }`) read from memory.
---@field items TeamCardListItem[] Structured list of `TeamCardListItem` objects mapped from `cards`.
---Reads and structures the disciplinary card list (yellow and red cards) for a single team in PES 6.
local TeamCardList = {}
TeamCardList.__index = TeamCardList

setmetatable(TeamCardList, { __index = Data })

---Creates a new `TeamCardList` instance.
---@param o? table Optional initial table containing `address`.
---@return TeamCardList
function TeamCardList:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function TeamCardList:setData()
    self.totalCards = self:getTotalCards()
    self.cards = self:getCards()
    self.items = self:getItems()
end

---@see Root.getSimpleName
function TeamCardList:getSimpleName()
    return "TeamCardList"
end

---Reads the total number of cards recorded for the team (field index 1).
---@return integer totalCards Total cards count.
function TeamCardList:getTotalCards()
    return self.address:readFieldByIndex(1)
end

---Reads the raw 2D array of card entries from `self.address.address`.
---@return integer[][] cards Raw list of `{ minute, card, player }` byte arrays.
function TeamCardList:getCards()
    return self:getDoubleArrayFromAddress(self.address.address, self:getTotalCards(), 4, 1, 3)
end

---Converts the raw `self.cards` matrix into an array of `TeamCardListItem` instances.
---@return TeamCardListItem[] items Structured card entries.
function TeamCardList:getItems()
    local arr = {}
    local len = self.totalCards

    for i = 1, len do
        local item = self.cards[i]
        arr[i] = TeamCardListItem:new({
            minute = item[1],
            card = item[2],
            player = item[3]
        })
    end

    return arr
end

return TeamCardList
end

package.preload["TeamCardListItem"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class TeamCardListItem : Data
---@field minute integer Raw minute byte (`0–255`) when the card was shown. Bits `0–6` (`value & 0x7F`) hold the base minute; if the most significant bit (`0x80` / `128`) is `1`, the card was shown during added/stoppage time.
---@field card integer Card type code in PES 6 (`39` = yellow card, `38` = second yellow / red card, `37` = straight red card).
---@field player integer Player identifier (`ID`) who received the card (direct ID without team bitmask, as home and away card lists are stored separately in memory).
---Represents a single disciplinary card entry (yellow, second yellow, or straight red) for a team in PES 6.
local TeamCardListItem = {}
TeamCardListItem.__index = TeamCardListItem

setmetatable(TeamCardListItem, { __index = Data })

---Creates a new `TeamCardListItem` instance.
---@param o? table Optional initial table containing `minute`, `card`, and `player`.
---@return TeamCardListItem
function TeamCardListItem:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Root.getSimpleName
function TeamCardListItem:getSimpleName()
    return "TeamCardListItem"
end

return TeamCardListItem
end

package.preload["TeamGoalscorerItem"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class TeamGoalscorerItem : Data
---@field player integer Direct player identifier (`ID`) who scored the goal(s) (no team bitmask, as home and away scorers are stored separately in memory).
---@field goalCount integer Total number of goals scored by this player during the match.
---@field minutes integer[] Array of raw minute bytes (`0–255`) for each goal scored by the player. For each element, bits `0–6` (`value & 0x7F`) hold the base minute; if the most significant bit (`0x80` / `128`) is `1`, the goal was scored during added/stoppage time.
---Represents a single goalscorer and their goal timestamps for a team in PES 6.
local TeamGoalscorerItem = {}
TeamGoalscorerItem.__index = TeamGoalscorerItem

setmetatable(TeamGoalscorerItem, { __index = Data })

---Creates a new `TeamGoalscorerItem` instance.
---@param o? table Optional initial table containing `player`, `goalCount`, and `minutes`.
---@return TeamGoalscorerItem
function TeamGoalscorerItem:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Root.getSimpleName
function TeamGoalscorerItem:getSimpleName()
    return "TeamGoalscorerItem"
end

return TeamGoalscorerItem
end

package.preload["TeamGoalscorerList"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local TeamGoalscorerItem = require("TeamGoalscorerItem")

---@class TeamGoalscorerList : Data
---@field address Address Memory address wrapper pointing to the team's goalscorers count, player IDs, goal counts, and goal minutes blocks.
---@field scorersCount integer Total number of distinct players who scored for the team.
---@field players integer[] Parallel array of player IDs corresponding to each scorer (`length = scorersCount`).
---@field goalCounts integer[] Parallel array of goal totals scored by each player (`length = scorersCount`).
---@field minutes integer[][] Parallel 2D array where `minutes[i]` holds the raw minute bytes for all goals scored by `players[i]`.
---@field goalscorers TeamGoalscorerItem[] Structured list of `TeamGoalscorerItem` objects combining `players`, `goalCounts`, and `minutes`.
---Reads and structures the list of goalscorers and their goal minutes for a single team in PES 6.
local TeamGoalscorerList = {}
TeamGoalscorerList.__index = TeamGoalscorerList

setmetatable(TeamGoalscorerList, { __index = Data })

---Creates a new `TeamGoalscorerList` instance.
---@param o? table Optional initial table containing `address`.
---@return TeamGoalscorerList
function TeamGoalscorerList:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function TeamGoalscorerList:setData()
    self.scorersCount = self:getScorersCount()
    self.players = self:getPlayers()
    self.goalCounts = self:getGoalCounts()
    self.minutes = self:getMinutes()
    self.goalscorers = self:getGoalscorers()
end

---@see Root.getSimpleName
function TeamGoalscorerList:getSimpleName()
    return "TeamGoalscorerList"
end

---Reads the total number of distinct goalscorers for the team (field index 1).
---@return integer scorersCount Number of players who scored.
function TeamGoalscorerList:getScorersCount()
    return self.address:readFieldByIndex(1)
end

---Reads the flat array of scorer player IDs (field index 2).
---@return integer[] players List of player IDs.
function TeamGoalscorerList:getPlayers()
    local address = self.address:addOffsetToAddress(2)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, self.scorersCount, 1, 1)
end

---Reads the flat array of goal counts per scorer (field index 3).
---@return integer[] goalCounts Number of goals scored by each corresponding player.
function TeamGoalscorerList:getGoalCounts()
    local address = self.address:addOffsetToAddress(2)

    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, self.scorersCount, 1, 1)
end

---Reads the 2D array of goal minute bytes for each scorer (field index 4, spaced by 10-byte intervals per player).
---@return integer[][] minutes Matrix of raw goal minute bytes per scorer.
function TeamGoalscorerList:getMinutes()
    local address = self.address:addOffsetToAddress(4)

    if not address then
        return {}
    end

    local len = self.scorersCount
    local interval = 10
    local typeValue = 1
    local sublen = self.goalCounts
    local arr = {}

    for i = 1, len do
        arr[i] = self:getArrayFromAddress(address, sublen[i], 1, typeValue)
        address = string.format("%X", tonumber(address, 16) + interval)
    end

    return arr
end

---Combines the parallel `players`, `goalCounts`, and `minutes` arrays into `TeamGoalscorerItem` instances.
---@return TeamGoalscorerItem[] goalscorers Structured goalscorer entries.
function TeamGoalscorerList:getGoalscorers()
    local arr = {}
    local len = self.scorersCount

    for i = 1, len do
        arr[i] = TeamGoalscorerItem:new({
            player = self.players[i],
            goalCount = self.goalCounts[i],
            minutes = self.minutes[i]
        })
    end

    return arr
end

return TeamGoalscorerList
end

package.preload["TeamPossessionHistory"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class TeamPossessionHistory : Data
---@field address Address Memory address wrapper pointing to the team's possession percentages (`+0`) and timeline history (`+20`/`+130`).
---@field side "home"|"away" Team side identifier used to compute total ball possession percentage.
---@field percentages integer[] 10-element array of team possession percentages across match intervals (`0–15`, `15–30`, `30–45`, `45–60`, `60–75`, `75–90`, `0–45`, `45–90`, `90–105`, `105–120`).
---@field history integer[] 60-element array representing possession percentages across 6 horizontal pitch lanes (top-to-bottom bands) for each of the 10 match intervals (`6 lanes × 10 intervals`).
---@field totalPercentage integer Overall match ball possession percentage (`0–100`) for the team.
---Represents ball possession percentages and match timeline history for a single team (home or away) in PES 6.
local TeamPossessionHistory = {}
TeamPossessionHistory.__index = TeamPossessionHistory

setmetatable(TeamPossessionHistory, { __index = Data })

---Creates a new `TeamPossessionHistory` instance.
---@param o? table Optional initial table containing `address` and `side`.
---@return TeamPossessionHistory
function TeamPossessionHistory:new(o)
    o = o or {}
    setmetatable(o, self)
    return o
end

---@see Data.setData
function TeamPossessionHistory:setData()
    self.percentages = self:getPercentages()
    self.history = self:getHistory()
    self.totalPercentage = self:getTotalPercentage()
end

---@see Root.getSimpleName
function TeamPossessionHistory:getSimpleName()
    return "TeamPossessionHistory"
end

---Calculates overall team ball possession percentage (`0–100`) from `pes6.exe+CD04BA` based on `self.side`.
---@return integer
function TeamPossessionHistory:getTotalPercentage()
    local localPercentage = readByte("pes6.exe+CD04BA") or 0

    if self.side == "home" then
        return localPercentage
    elseif self.side == "away" then
        return 100 - localPercentage
    else
        return 0
    end
end

---Reads the 10 interval possession percentages for the team (field index 1).
---@return integer[]
function TeamPossessionHistory:getPercentages()
    local address = self.address:addOffsetToAddress(1)
    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 10, 1, 1)
end

---Reads the 60-point possession timeline history array for the team (field index 2).
---@return integer[]
function TeamPossessionHistory:getHistory()
    local address = self.address:addOffsetToAddress(2)
    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 60, 2, 1)
end

return TeamPossessionHistory
end

package.preload["TeamShotsOnGoal"] = function(...)
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias

local Data = require("Data")
local Address = require("Address")

---@alias ShotStep { team: integer, playerId: integer, playerPosition: integer, flag: integer, actionType: integer, startX: number, startY: number, endX: number, endY: number, targetX: number, targetY: number }
---Single touch/action node inside a shot buildup sequence (`32 bytes` per step):
---* `team`: `0` = Home, `1` = Away.
---* `playerId`: Player ID matching `MatchPlayers`.
---* `playerPosition`: `0` = GK (`PT`), `1` = DF (`DE`), `2` = MF (`ME`), `3` = FW (`DL`).
---* `flag`: Contact/dribble state flag.
---* `actionType`: Action code (low pass, shot, loose ball, etc.).
---* `startX`, `startY`, `endX`, `endY`, `targetX`, `targetY`: Pitch float coordinates for the ball trajectory.

---@alias ShotRecord { shooterNodeIndex: integer, assistNodeIndex: integer, homeScore: integer, awayScore: integer, distance: integer, minute: integer, stepsCount: integer, steps: ShotStep[] }
---Detailed shot event record (`12 bytes` header + dynamic `steps` array):
---* `shooterNodeIndex`: 0-based index into `steps` identifying the shooter's action node.
---* `assistNodeIndex`: 0-based index into `steps` identifying the assister's action node.
---* `homeScore`, `awayScore`: Match score at the moment of the shot.
---* `distance`: Shot distance to goal.
---* `minute`: Match minute when the shot occurred.
---* `stepsCount`: Number of buildup nodes in `steps`.
---* `steps`: Ordered list of `ShotStep` nodes leading up to and including the shot.

---@class TeamShotsOnGoal : Data
---@field address Address Memory address wrapper pointing to the shared match shots buffer (`pes6.exe+CD31F4`).
---@field countAddr Address Memory address wrapper pointing to the total match shots counter (`pes6.exe+CD31F0`).
---@field side "home"|"away" Team side identifier used to filter shots belonging to this team.
---@field shots ShotRecord[] Filtered list of shot records taken by the team.
---@field totalShots integer Total number of shots taken by the team (`#self.shots`).
---Filters and decodes play-by-play shot sequences (including buildup passes and ball coordinates) for a single team in PES 6.
local TeamShotsOnGoal = {}
TeamShotsOnGoal.__index = TeamShotsOnGoal

setmetatable(TeamShotsOnGoal, { __index = Data })

local SIDE_TO_TEAM_FLAG = {
    home = 0,
    away = 1
}

---Creates a new `TeamShotsOnGoal` instance.
---@param o? table Optional initial table containing `address`, `countAddr`, and `side`.
---@return TeamShotsOnGoal
function TeamShotsOnGoal:new(o)
    o = o or {}
    setmetatable(o, self)
    return o
end

---@see Data.setData
function TeamShotsOnGoal:setData()
    self.countAddr:refresh()
    self.address:refresh()

    self.shots = self:getShots()
    self.totalShots = #self.shots
end

---@see Root.getSimpleName
function TeamShotsOnGoal:getSimpleName()
    return "TeamShotsOnGoal"
end

---Reads the 32-byte buildup action nodes (`stepsCount` entries) starting at `stepsPtrDec`.
---@param stepsPtrDec integer Decimal memory pointer to the shot's step array.
---@param stepsCount integer Number of buildup steps to read.
---@return ShotStep[] steps Ordered list of buildup nodes.
function TeamShotsOnGoal:buildShotSteps(stepsPtrDec, stepsCount)
    local steps = {}
    local stepsBaseHex = string.format("%X", stepsPtrDec)

    for j = 0, stepsCount - 1 do
        local stepAddr = Address:create(
            stepsBaseHex,
            { 0, 1, 2, 3, 4, 8, 12, 16, 20, 24, 28 },
            { 1, 1, 1, 1, 1, 5, 5, 5, 5, 5, 5 },
            j * 32
        )

        table.insert(steps, {
            team           = stepAddr:readFieldByIndex(1), -- +0x00: 0 = Home, 1 = Away
            playerId       = stepAddr:readFieldByIndex(2), -- +0x01: ID exacto en MatchPlayers (04 = Abidal, 09 = Nasri...)
            playerPosition = stepAddr:readFieldByIndex(3), -- +0x02: 0 = PT, 1 = DE, 2 = ME, 3 = DL
            flag           = stepAddr:readFieldByIndex(4), -- +0x03: Flag de contacto/conducción
            actionType     = stepAddr:readFieldByIndex(5), -- +0x04: Tipo de acción (Pase bajo, Disparo, Balón suelto...)
            startX         = stepAddr:readFieldByIndex(6),
            startY         = stepAddr:readFieldByIndex(7),
            endX           = stepAddr:readFieldByIndex(8),
            endY           = stepAddr:readFieldByIndex(9),
            targetX        = stepAddr:readFieldByIndex(10),
            targetY        = stepAddr:readFieldByIndex(11)
        })
    end

    return steps
end

---Iterates through all recorded match shots and returns only those taken by `self.side`.
---@return ShotRecord[] shotsList Filtered shot records for the team.
function TeamShotsOnGoal:getShots()
    local shotsList = {}
    local targetTeamFlag = SIDE_TO_TEAM_FLAG[self.side] or 0
    local totalMatchShots = self.countAddr:readFieldByIndex(1) or 0

    for i = 0, totalMatchShots - 1 do
        local shotAddr = Address:create(
            self.address.address,
            { 0, 1, 2, 3, 4, 6, 7, 8 },
            { 1, 1, 1, 1, 2, 1, 1, 3 },
            i * 12
        )

        local shotNodeIndex = shotAddr:readFieldByIndex(1) or 0
        local stepsCount    = shotAddr:readFieldByIndex(7) or 0
        local stepsPtrDec   = shotAddr:readFieldByIndex(8) or 0
        local steps         = self:buildShotSteps(stepsPtrDec, stepsCount)

        local shooterNode  = steps[shotNodeIndex + 1]
        local shotTeamFlag = shooterNode and shooterNode.team or 0

        if shotTeamFlag == targetTeamFlag then
            table.insert(shotsList, {
                shooterNodeIndex = shotNodeIndex,
                assistNodeIndex  = shotAddr:readFieldByIndex(2),
                homeScore        = shotAddr:readFieldByIndex(3),
                awayScore        = shotAddr:readFieldByIndex(4),
                distance         = shotAddr:readFieldByIndex(5),
                minute           = shotAddr:readFieldByIndex(6),
                stepsCount       = stepsCount,
                steps            = steps
            })
        end
    end

    return shotsList
end

return TeamShotsOnGoal
end

package.preload["TeamSubstitutionsList"] = function(...)
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias

local Data = require("Data")
local Address = require("Address")

---@alias SubstitutionRecord { slot: integer, playerInId: integer, playerOutId: integer, minute: integer }
---Single substitution entry (`8-byte` stride, up to `6` slots per team):
---* `slot`: 0-based substitution slot index (`0–5`).
---* `playerInId`: Direct player ID entering the pitch (`255` indicates empty/invalid slot).
---* `playerOutId`: Direct player ID leaving the pitch (`255` indicates empty/invalid slot).
---* `minute`: Raw minute byte (`0–255`). Bits `0–6` (`value & 0x7F`) hold the base minute; if the most significant bit (`0x80` / `128`) is `1`, the substitution occurred during added/stoppage time.

---@class TeamSubstitutionsList : Data
---@field countAddress Address Memory address wrapper pointing to the team's substitution counter (`1 byte`).
---@field listAddress Address Memory address wrapper pointing to the team's substitution slots array (`6 slots × 8-byte stride`).
---@field totalSubstitutions integer Number of substitutions performed by the team (clamped to `0–6`).
---@field substitutions SubstitutionRecord[] Ordered list of valid substitution records for the team.
---Reads and structures the substitution history for a single team (home or away) in PES 6.
local TeamSubstitutionsList = {}
TeamSubstitutionsList.__index = TeamSubstitutionsList

setmetatable(TeamSubstitutionsList, { __index = Data })

local SUB_STRIDE = 8
local MAX_SLOTS  = 6

local ALL_OFFSETS = {}
local ALL_SIZES   = {}
for i = 0, MAX_SLOTS - 1 do
    local base = i * SUB_STRIDE
    table.insert(ALL_OFFSETS, base)
    table.insert(ALL_OFFSETS, base + 1)
    table.insert(ALL_OFFSETS, base + 2)

    table.insert(ALL_SIZES, 1)
    table.insert(ALL_SIZES, 1)
    table.insert(ALL_SIZES, 1)
end

---Creates a new `TeamSubstitutionsList` instance bound to the given counter and list memory addresses.
---@param countAddrStr HexAddress Memory address storing the team's substitution count.
---@param listBaseAddrStr HexAddress Base memory address of the team's substitution slots buffer.
---@return TeamSubstitutionsList
function TeamSubstitutionsList:new(countAddrStr, listBaseAddrStr)
    local instance = setmetatable({}, TeamSubstitutionsList)
    instance.countAddress = Address:create(countAddrStr, { 0 }, { 1 })
    instance.listAddress  = Address:create(listBaseAddrStr, ALL_OFFSETS, ALL_SIZES)

    instance.totalSubstitutions = 0
    instance.substitutions = {}
    return instance
end

---@see Data.setData
function TeamSubstitutionsList:setData()
    self.countAddress:refresh()
    local total = self.countAddress:readFieldByIndex(1) or 0
    if total > MAX_SLOTS then
        total = MAX_SLOTS
    end

    self.totalSubstitutions = total
    self.substitutions = {}

    if total <= 0 then
        return
    end

    self.listAddress:refresh()

    for i = 0, total - 1 do
        local fieldBase   = i * 3
        local playerInId  = self.listAddress:readFieldByIndex(fieldBase + 1)
        local playerOutId = self.listAddress:readFieldByIndex(fieldBase + 2)
        local minute      = self.listAddress:readFieldByIndex(fieldBase + 3)

        if playerInId ~= nil and playerInId ~= 255 and playerOutId ~= nil and playerOutId ~= 255 then
            table.insert(self.substitutions, {
                slot        = i,
                playerInId  = playerInId,
                playerOutId = playerOutId,
                minute      = minute or 0
            })
        end
    end
end

---@see Root.getSimpleName
function TeamSubstitutionsList:getSimpleName()
    return "TeamSubstitutionsList"
end

return TeamSubstitutionsList
end

package.preload["IndividualMatchData"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local TeamIndividualMatchDataList = require("TeamIndividualMatchDataList")

---@class IndividualMatchData : Data
---@field home TeamIndividualMatchDataList Individual match statistics for all participating home team players (`baseAddress = "010CF63E"`).
---@field away TeamIndividualMatchDataList Individual match statistics for all participating away team players (`baseAddress = "010CFD8E"`).
---Aggregates per-player individual match performance and statistics for both home and away teams in PES 6.
local IndividualMatchData = {}
IndividualMatchData.__index = IndividualMatchData

setmetatable(IndividualMatchData, { __index = Data })

IndividualMatchData.home = TeamIndividualMatchDataList:new({ baseAddress = "010CF63E", side = "home" })
IndividualMatchData.away = TeamIndividualMatchDataList:new({ baseAddress = "010CFD8E", side = "away" })

---@see Data.setData
function IndividualMatchData:setData()
    if self.home then
        self.home:setData()
    end

    if self.away then
        self.away:setData()
    end
end

---@see Root.getSimpleName
function IndividualMatchData:getSimpleName()
    return "IndividualMatchData"
end

return IndividualMatchData
end

package.preload["MatchPlayerCornerKick"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPlayerCornerKick : Data
---@field address Address Memory address wrapper pointing to the player's bit-packed corner kick statistics struct.
---@field cornerKickTotal integer Total corner kicks taken by the player.
---@field cornerKickLeft integer Corner kicks taken by the player from the left side.
---@field cornerKickRight integer Corner kicks taken by the player from the right side.
---Represents individual player-level corner kick statistics (total, left, and right) in PES 6.
local MatchPlayerCornerKick = {}
MatchPlayerCornerKick.__index = MatchPlayerCornerKick

setmetatable(MatchPlayerCornerKick, { __index = Data })

---Creates a new `MatchPlayerCornerKick` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerCornerKick
function MatchPlayerCornerKick:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerCornerKick:setData()
    self.cornerKickTotal = self:getCornerKickTotal()
    self.cornerKickLeft = self:getCornerKickLeft()
    self.cornerKickRight = self:getCornerKickRight()
end

---@see Root.getSimpleName
function MatchPlayerCornerKick:getSimpleName()
    return "MatchPlayerCornerKick"
end

---Reads total corner kicks taken by the player from field index 1 (ignoring parity bit 2).
---@return integer
function MatchPlayerCornerKick:getCornerKickTotal()
    return self:readBaseValueIgnoringParity2(1)
end

---Reads left-side corner kicks taken by the player across field indices 3 and 4 (64-step bit pattern).
---@return integer
function MatchPlayerCornerKick:getCornerKickLeft()
    return self:readBaseValueBasedOnPattern64(3, 4)
end

---Reads right-side corner kicks taken by the player across field indices 2 and 3 (parity-based bit pattern).
---@return integer
function MatchPlayerCornerKick:getCornerKickRight()
    return self:readBaseValueBasedOnParity(2, 3)
end

return MatchPlayerCornerKick
end

package.preload["MatchPlayerDribbling"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPlayerDribbling : Data
---@field address Address Memory address wrapper pointing to the player's dribbling statistics struct.
---@field number integer Total number of dribbles performed by the player.
---@field distanceTraveled number Total distance traveled by the player while dribbling the ball (in meters).
---Represents individual player-level dribbling statistics (dribble count and distance covered) in PES 6.
local MatchPlayerDribbling = {}
MatchPlayerDribbling.__index = MatchPlayerDribbling

setmetatable(MatchPlayerDribbling, { __index = Data })

---Creates a new `MatchPlayerDribbling` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerDribbling
function MatchPlayerDribbling:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerDribbling:setData()
    self.number = self:getNumber()
    self.distanceTraveled = self:getDistanceTraveled()
end

---@see Root.getSimpleName
function MatchPlayerDribbling:getSimpleName()
    return "MatchPlayerDribbling"
end

---Reads total dribbles performed by the player (field index 1).
---@return integer
function MatchPlayerDribbling:getNumber()
    return self.address:readFieldByIndex(1)
end

---Reads total distance covered while dribbling across field indices 2 and 3 (encoded float pattern).
---@return number
function MatchPlayerDribbling:getDistanceTraveled()
    return self:readBaseValueBasedOnFloatPattern(2, 3)
end

return MatchPlayerDribbling
end

package.preload["MatchPlayerFoulKicks"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPlayerFoulKicks : Data
---@field address Address Memory address wrapper pointing to the player's bit-packed free kick statistics struct.
---@field numberOfFoulKick integer Total free kicks taken by the player.
---@field directFoulKick integer Direct free kicks taken by the player.
---@field pass integer Free kicks played as a pass by the player.
---@field shotsOnGoal integer Free kicks taken by the player resulting in a shot on target.
---@field indirectFoulKick integer Indirect free kicks taken by the player.
---Represents individual player-level free kick statistics (total, direct, indirect, passes, and shots on goal) in PES 6.
local MatchPlayerFoulKicks = {}
MatchPlayerFoulKicks.__index = MatchPlayerFoulKicks

setmetatable(MatchPlayerFoulKicks, { __index = Data })

---Creates a new `MatchPlayerFoulKicks` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerFoulKicks
function MatchPlayerFoulKicks:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerFoulKicks:setData()
    self.numberOfFoulKick = self:getNumberOfFoulKick()
    self.directFoulKick = self:getDirectFoulKick()
    self.pass = self:getPass()
    self.shotsOnGoal = self:getShotsOnGoal()
    self.indirectFoulKick = self:getIndirectFoulKick()
end

---@see Root.getSimpleName
function MatchPlayerFoulKicks:getSimpleName()
    return "MatchPlayerFoulKicks"
end

---Reads total free kicks taken by the player from field index 1 (ignoring parity bit).
---@return integer
function MatchPlayerFoulKicks:getNumberOfFoulKick()
    return self:readBaseValueIgnoringParity(1)
end

---Reads direct free kicks taken by the player from field index 2 (ignoring parity bit).
---@return integer
function MatchPlayerFoulKicks:getDirectFoulKick()
    return self:readBaseValueIgnoringParity(2)
end

---Reads free kicks played as a pass across field indices 2 and 3 (parity-based bit pattern).
---@return integer
function MatchPlayerFoulKicks:getPass()
    return self:readBaseValueBasedOnParity(2, 3)
end

---Reads free kicks resulting in a shot on target across field indices 3 and 4 (32-step bit pattern).
---@return integer
function MatchPlayerFoulKicks:getShotsOnGoal()
    return self:readBaseValueBasedOnPattern32(3, 4)
end

---Reads indirect free kicks taken by the player from field index 4 (ignoring parity bit 8).
---@return integer
function MatchPlayerFoulKicks:getIndirectFoulKick()
    return self:readBaseValueIgnoringParity8(4)
end

return MatchPlayerFoulKicks
end

package.preload["MatchPlayerFouls"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Bit = require("Bit")

---@class MatchPlayerFouls : Data
---@field address Address Memory address wrapper pointing to the player's bit-packed fouls, offsides, and disciplinary cards struct.
---@field fouls integer Total fouls committed by the player.
---@field directFouls integer Fouls committed by the player resulting in a direct free kick.
---@field indirectFouls integer Fouls committed by the player resulting in an indirect free kick.
---@field offside integer Total offside calls against the player (decoded across field indices 3 and 4).
---@field yellowCards integer Total yellow cards received by the player (upper nibble of field index 4).
---@field redCards integer Red card indicator for the player (`1` if sent off, `0` otherwise; bit 3 of field index 4).
---Represents individual player-level fouls, offsides, and disciplinary card statistics in PES 6.
local MatchPlayerFouls = {}
MatchPlayerFouls.__index = MatchPlayerFouls

setmetatable(MatchPlayerFouls, { __index = Data })

---Creates a new `MatchPlayerFouls` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerFouls
function MatchPlayerFouls:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerFouls:setData()
    self.fouls = self:getFouls()
    self.directFouls = self:getDirectFouls()
    self.indirectFouls = self:getIndirectFouls()
    self.offside = self:getOffside()
    self.yellowCards = self:getYellowCards()
    self.redCards = self:getRedCards()
end

---@see Root.getSimpleName
function MatchPlayerFouls:getSimpleName()
    return "MatchPlayerFouls"
end

---Reads total fouls committed by the player from field index 1 (ignoring parity bit 2).
---@return integer
function MatchPlayerFouls:getFouls()
    return self:readBaseValueIgnoringParity2(1)
end

---Reads fouls resulting in a direct free kick (field index 2).
---@return integer
function MatchPlayerFouls:getDirectFouls()
    return self.address:readFieldByIndex(2)
end

---Reads fouls resulting in an indirect free kick from field index 3 (stripping the `0x80` bit flag).
---@return integer
function MatchPlayerFouls:getIndirectFouls()
    local byte1 = self.address:readFieldByIndex(3)
    if not byte1 then return 0 end

    if byte1 >= 0x80 then
        return byte1 - 0x80
    else
        return byte1
    end
end

---Decodes total offside calls against the player across bit-packed bytes at field indices 3 and 4.
---@return integer
function MatchPlayerFouls:getOffside()
    local byte1 = self.address:readFieldByIndex(3)
    local byte2 = self.address:readFieldByIndex(4)
    if not byte1 or not byte2 then return 0 end

    local lowNibbleSecond = Bit.band(byte2, 0x0F)
    local baseOffsides = 0

    if lowNibbleSecond >= 8 then
        baseOffsides = (lowNibbleSecond - 8) * 2
    else
        baseOffsides = lowNibbleSecond * 2
    end

    local highNibbleFirst = Bit.rshift(Bit.band(byte1, 0xF0), 4)
    local isOdd = Bit.band(highNibbleFirst, 0x08) == 0x08

    local totalOffsides = baseOffsides
    if isOdd then
        totalOffsides = totalOffsides + 1
    end

    return totalOffsides
end

---Reads yellow cards received by the player from the upper nibble (`0xF0 >> 4`) of field index 4.
---@return integer
function MatchPlayerFouls:getYellowCards()
    local byte1 = self.address:readFieldByIndex(4)
    if not byte1 then return 0 end
    return Bit.rshift(Bit.band(byte1, 0xF0), 4)
end

---Reads red card status (`1` or `0`) from bit 3 (`lowNibble >= 8`) of field index 4.
---@return integer
function MatchPlayerFouls:getRedCards()
    local byte1 = self.address:readFieldByIndex(4)
    if not byte1 then return 0 end
    local lowNibble = Bit.band(byte1, 0x0F)
    if lowNibble >= 8 then
        return 1
    else
        return 0
    end
end

return MatchPlayerFouls
end

package.preload["MatchPlayerGoalkeeper"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPlayerGoalkeeper : Data
---@field address Address Memory address wrapper pointing to the goalkeeper's match statistics struct.
---@field shotsOnGoalInArea integer Opponent shots on target faced from inside the penalty area.
---@field shotsOnGoalOutArea integer Opponent shots on target faced from outside the penalty area.
---@field missedShotsInArea integer Opponent off-target shots faced from inside the penalty area.
---@field missedShotsOutArea integer Opponent off-target shots faced from outside the penalty area.
---@field savesInArea integer Saves made against shots taken from inside the penalty area.
---@field savesOutArea integer Saves made against shots taken from outside the penalty area.
---@field clearances integer Total ball clearances performed by the goalkeeper.
---@field goalKicks integer Total goal kicks taken by the goalkeeper.
---@field shotsOnGoal integer Computed total opponent shots on target faced (`shotsOnGoalInArea + shotsOnGoalOutArea`).
---@field missedShots integer Computed total opponent off-target shots faced (`missedShotsInArea + missedShotsOutArea`).
---@field saves integer Computed total saves made (`savesInArea + savesOutArea`).
---@field opponentShots integer Computed total opponent shots faced (`shotsOnGoal + missedShots`).
---Represents individual goalkeeper match statistics (saves, shots faced by zone, clearances, and goal kicks) in PES 6.
local MatchPlayerGoalkeeper = {}
MatchPlayerGoalkeeper.__index = MatchPlayerGoalkeeper

setmetatable(MatchPlayerGoalkeeper, { __index = Data })

---Creates a new `MatchPlayerGoalkeeper` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerGoalkeeper
function MatchPlayerGoalkeeper:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerGoalkeeper:setData()
    self.shotsOnGoalInArea  = self:getShotsOnGoalInArea()
    self.shotsOnGoalOutArea = self:getShotsOnGoalOutArea()
    self.missedShotsInArea  = self:getMissedShotsInArea()
    self.missedShotsOutArea = self:getMissedShotsOutArea()
    self.savesInArea        = self:getSavesInArea()
    self.savesOutArea       = self:getSavesOutArea()
    self.clearances         = self:getClearances()
    self.goalKicks          = self:getGoalKicks()

    self.shotsOnGoal        = self:getShotsOnGoal()
    self.missedShots        = self:getMissedShots()
    self.saves              = self:getSaves()
    self.opponentShots      = self:getOpponentShots()
end

---@see Root.getSimpleName
function MatchPlayerGoalkeeper:getSimpleName()
    return "MatchPlayerGoalkeeper"
end

---Reads opponent shots on target faced from inside the penalty box (field index 1).
---@return integer
function MatchPlayerGoalkeeper:getShotsOnGoalInArea()
    return self.address:readFieldByIndex(1)
end

---Reads opponent shots on target faced from outside the penalty box (field index 2).
---@return integer
function MatchPlayerGoalkeeper:getShotsOnGoalOutArea()
    return self.address:readFieldByIndex(2)
end

---Reads opponent missed shots faced from inside the penalty box (field index 3).
---@return integer
function MatchPlayerGoalkeeper:getMissedShotsInArea()
    return self.address:readFieldByIndex(3)
end

---Reads opponent missed shots faced from outside the penalty box (field index 4).
---@return integer
function MatchPlayerGoalkeeper:getMissedShotsOutArea()
    return self.address:readFieldByIndex(4)
end

---Reads saves made against shots from inside the penalty box (field index 5).
---@return integer
function MatchPlayerGoalkeeper:getSavesInArea()
    return self.address:readFieldByIndex(5)
end

---Reads saves made against shots from outside the penalty box (field index 6).
---@return integer
function MatchPlayerGoalkeeper:getSavesOutArea()
    return self.address:readFieldByIndex(6)
end

---Reads total clearances made by the goalkeeper (field index 7).
---@return integer
function MatchPlayerGoalkeeper:getClearances()
    return self.address:readFieldByIndex(7)
end

---Reads total goal kicks taken by the goalkeeper (field index 8).
---@return integer
function MatchPlayerGoalkeeper:getGoalKicks()
    return self.address:readFieldByIndex(8)
end

---Calculates total opponent shots on target faced (`shotsOnGoalInArea + shotsOnGoalOutArea`).
---@return integer
function MatchPlayerGoalkeeper:getShotsOnGoal()
    return self:getShotsOnGoalInArea() + self:getShotsOnGoalOutArea()
end

---Calculates total opponent off-target shots faced (`missedShotsInArea + missedShotsOutArea`).
---@return integer
function MatchPlayerGoalkeeper:getMissedShots()
    return self:getMissedShotsInArea() + self:getMissedShotsOutArea()
end

---Calculates total saves made by the goalkeeper (`savesInArea + savesOutArea`).
---@return integer
function MatchPlayerGoalkeeper:getSaves()
    return self:getSavesInArea() + self:getSavesOutArea()
end

---Calculates total opponent shots faced (`shotsOnGoal + missedShots`).
---@return integer
function MatchPlayerGoalkeeper:getOpponentShots()
    return self:getShotsOnGoal() + self:getMissedShots()
end

return MatchPlayerGoalkeeper
end

package.preload["MatchPlayerHeatmap"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPlayerHeatmap : Data
---@field address Address Memory address wrapper pointing to the player's 18-zone pitch heatmap arrays.
---@field playZone integer[] 18-zone pitch array representing general movement/play activity zones for the player.
---@field shotZone integer[] 18-zone pitch array representing shooting locations for the player.
---@field possessionZone integer[] 18-zone pitch array representing ball possession/touch zones for the player.
---Represents individual player-level 18-zone pitch heatmaps (play, shot, and possession zones) in PES 6.
local MatchPlayerHeatmap = {}
MatchPlayerHeatmap.__index = MatchPlayerHeatmap

setmetatable(MatchPlayerHeatmap, { __index = Data })

---Creates a new `MatchPlayerHeatmap` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerHeatmap
function MatchPlayerHeatmap:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerHeatmap:setData()
    self.playZone = self:getPlayZone()
    self.shotZone = self:getShotZone()
    self.possessionZone = self:getPossessionZone()
end

---@see Root.getSimpleName
function MatchPlayerHeatmap:getSimpleName()
    return "MatchPlayerHeatmap"
end

---Reads the 18-zone general play heatmap array (field index 1).
---@return integer[]
function MatchPlayerHeatmap:getPlayZone()
    local address = self.address:addOffsetToAddress(1)
    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 18, 1, 1)
end

---Reads the 18-zone shooting heatmap array (field index 2).
---@return integer[]
function MatchPlayerHeatmap:getShotZone()
    local address = self.address:addOffsetToAddress(2)
    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 18, 1, 1)
end

---Reads the 18-zone ball possession heatmap array (field index 3).
---@return integer[]
function MatchPlayerHeatmap:getPossessionZone()
    local address = self.address:addOffsetToAddress(3)
    if not address then
        return {}
    end

    return self:getArrayFromAddress(address, 18, 1, 1)
end

return MatchPlayerHeatmap
end

package.preload["MatchPlayerPass"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPlayerPass : Data
---@field address Address Memory address wrapper pointing to the player's bit-packed passing statistics struct.
---@field passes integer Total passes attempted by the player.
---@field crossPasses integer Total crosses attempted by the player.
---@field successes integer Total completed passes by the player.
---Represents individual player-level passing statistics (total passes, crosses, and completed passes) in PES 6.
local MatchPlayerPass = {}
MatchPlayerPass.__index = MatchPlayerPass

setmetatable(MatchPlayerPass, { __index = Data })

---Creates a new `MatchPlayerPass` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerPass
function MatchPlayerPass:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerPass:setData()
    self.passes = self:getPasses()
    self.crossPasses = self:getCrossPasses()
    self.successes = self:getSuccesses()
end

---@see Root.getSimpleName
function MatchPlayerPass:getSimpleName()
    return "MatchPlayerPass"
end

---Reads total passes attempted by the player across field indices 1 and 2 (64-step bit pattern).
---@return integer
function MatchPlayerPass:getPasses()
    return self:readBaseValueBasedOnPattern64(1, 2)
end

---Reads total crosses attempted by the player from field index 4 (ignoring parity bit 4).
---@return integer
function MatchPlayerPass:getCrossPasses()
    return self:readBaseValueIgnoringParity4(4)
end

---Reads total completed passes by the player (field index 3).
---@return integer
function MatchPlayerPass:getSuccesses()
    return self.address:readFieldByIndex(3)
end

return MatchPlayerPass
end

package.preload["MatchPlayerPassesCut"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPlayerPassesCut : Data
---@field address Address Memory address wrapper pointing to the player's interceptions statistics struct.
---@field numberOfPassesCut integer Total opponent passes intercepted by the player.
---Represents individual player-level pass interception statistics in PES 6.
local MatchPlayerPassesCut = {}
MatchPlayerPassesCut.__index = MatchPlayerPassesCut

setmetatable(MatchPlayerPassesCut, { __index = Data })

---Creates a new `MatchPlayerPassesCut` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerPassesCut
function MatchPlayerPassesCut:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerPassesCut:setData()
    self.numberOfPassesCut = self:getNumberOfPassesCut()
end

---@see Root.getSimpleName
function MatchPlayerPassesCut:getSimpleName()
    return "MatchPlayerPassesCut"
end

---Reads total opponent passes intercepted by the player (field index 1).
---@return integer
function MatchPlayerPassesCut:getNumberOfPassesCut()
    return self.address:readFieldByIndex(1)
end

return MatchPlayerPassesCut
end

package.preload["MatchPlayerPerformance"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPlayerPerformance : Data
---@field address Address Memory address wrapper pointing to the player's match rating, minutes played, and position bytes.
---@field classification number Post-match player rating on a `0.0–10.0` scale in `0.5` increments (`0` if the player did not participate / `0xF5`).
---@field minutes number Total match minutes played by the player (`0` if unused substitute).
---@field position integer Tactical field position code assigned to the player during the match (upper nibble of field index 2).
---Represents individual player-level match performance summary (match rating, minutes played, and tactical position) in PES 6.
local MatchPlayerPerformance = {}
MatchPlayerPerformance.__index = MatchPlayerPerformance

setmetatable(MatchPlayerPerformance, { __index = Data })

---Creates a new `MatchPlayerPerformance` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerPerformance
function MatchPlayerPerformance:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerPerformance:setData()
    self.classification = self:getClassification()
    self.minutes = self:getMinutes()
    self.position = self:getPosition()
end

---@see Root.getSimpleName
function MatchPlayerPerformance:getSimpleName()
    return "MatchPlayerPerformance"
end

---Decodes the player's match rating (`0.0–10.0` in `0.5` steps) from the lower nibble of field index 1 (`0` if `0xF5`).
---@return number
function MatchPlayerPerformance:getClassification()
    local byte1 = self.address:readFieldByIndex(1)

    if byte1 == 0xF5 then
        return 0
    end

    return (byte1 & 0x0F) / 2
end

---Decodes total minutes played by the player across bit-packed bytes at field indices 1 and 2 (`0` if unused).
---@return number
function MatchPlayerPerformance:getMinutes()
    local byte1 = self.address:readFieldByIndex(1)
    local byte2 = self.address:readFieldByIndex(2)

    if byte1 == 0xF5 and (byte2 & 0x0F) == 0x0F then
        return 0
    end

    local value1 = ((byte2 >> 4) & 0x0F) * 8
    local value2 = byte2 & 0x0F

    if (byte1 & 0x08) ~= 0 then
        value2 = value2 / 2
    else
        value2 = (value2 - 1) / 2
    end

    return value1 + value2
end

---Reads the player's tactical position code from the upper nibble (`(byte >> 4) & 0x0F`) of field index 2.
---@return integer
function MatchPlayerPerformance:getPosition()
    local byte1 = self.address:readFieldByIndex(2)
    return (byte1 >> 4) & 0x0F
end

return MatchPlayerPerformance
end

package.preload["MatchPlayerPossessionZone"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPlayerPossessionZone : Data
---@field address Address Memory address wrapper pointing to the player's ball possession counter.
---@field number integer Total ball possession count/touches recorded for the player.
---Represents individual player-level ball possession count in PES 6.
local MatchPlayerPossessionZone = {}
MatchPlayerPossessionZone.__index = MatchPlayerPossessionZone

setmetatable(MatchPlayerPossessionZone, { __index = Data })

---Creates a new `MatchPlayerPossessionZone` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerPossessionZone
function MatchPlayerPossessionZone:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerPossessionZone:setData()
    self.number = self:getNumber()
end

---@see Root.getSimpleName
function MatchPlayerPossessionZone:getSimpleName()
    return "MatchPlayerPossessionZone"
end

---Reads the player's ball possession count (field index 1).
---@return integer
function MatchPlayerPossessionZone:getNumber()
    return self.address:readFieldByIndex(1)
end

return MatchPlayerPossessionZone
end

package.preload["MatchPlayerScoreBoard"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPlayerScoreBoard : Data
---@field address Address Memory address wrapper pointing to the player's bit-packed goals and assists struct.
---@field goals integer Open-play goals scored by the player.
---@field totalGoals integer Total goals scored by the player across the match.
---@field penalties integer Penalty kick goals scored by the player.
---@field foulKick integer Direct free kick goals scored by the player.
---@field assists integer Total goal assists credited to the player.
---Represents individual player-level scoring and assist breakdown statistics in PES 6.
local MatchPlayerScoreBoard = {}
MatchPlayerScoreBoard.__index = MatchPlayerScoreBoard

setmetatable(MatchPlayerScoreBoard, { __index = Data })

---Creates a new `MatchPlayerScoreBoard` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerScoreBoard
function MatchPlayerScoreBoard:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerScoreBoard:setData()
    self.goals = self:getGoals()
    self.totalGoals = self:getTotalGoals()
    self.penalties = self:getPenalties()
    self.foulKick = self:getFoulKick()
    self.assists = self:getAssists()
end

---@see Root.getSimpleName
function MatchPlayerScoreBoard:getSimpleName()
    return "MatchPlayerScoreBoard"
end

---Reads open-play goals scored by the player from field index 1 (ignoring parity bit).
---@return integer
function MatchPlayerScoreBoard:getGoals()
    return self:readBaseValueIgnoringParity(1)
end

---Reads total goals scored by the player from field index 2 (ignoring parity bit).
---@return integer
function MatchPlayerScoreBoard:getTotalGoals()
    return self:readBaseValueIgnoringParity(2)
end

---Reads penalty goals scored by the player from field index 3 (ignoring parity bit 8).
---@return integer
function MatchPlayerScoreBoard:getPenalties()
    return self:readBaseValueIgnoringParity8(3)
end

---Reads free kick goals scored by the player from field index 4 (ignoring parity bit 2).
---@return integer
function MatchPlayerScoreBoard:getFoulKick()
    return self:readBaseValueIgnoringParity2(4)
end

---Reads total assists credited to the player from field index 5 (ignoring parity bit 4).
---@return integer
function MatchPlayerScoreBoard:getAssists()
    return self:readBaseValueIgnoringParity4(5)
end

return MatchPlayerScoreBoard
end

package.preload["MatchPlayerShotsOnGoal"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchPlayerShotsOnGoal : Data
---@field address Address Memory address wrapper pointing to the player's bit-packed shooting statistics struct.
---@field shots integer Total shot attempts taken by the player.
---@field shotsOnGoal integer Shots directed on target by the player.
---@field goalkeeperSaves integer Shots taken by the player saved by the opposing goalkeeper.
---@field inTheArea integer Shots taken by the player from inside the penalty area.
---@field header integer Headed shot attempts taken by the player.
---@field rightFoot integer Right-footed shot attempts taken by the player.
---@field leftFoot integer Left-footed shot attempts taken by the player.
---Represents individual player-level shooting breakdown statistics (total, on target, saves, box shots, and body part) in PES 6.
local MatchPlayerShotsOnGoal = {}
MatchPlayerShotsOnGoal.__index = MatchPlayerShotsOnGoal

setmetatable(MatchPlayerShotsOnGoal, { __index = Data })

---Creates a new `MatchPlayerShotsOnGoal` instance.
---@param o? table Optional initial table containing `address`.
---@return MatchPlayerShotsOnGoal
function MatchPlayerShotsOnGoal:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchPlayerShotsOnGoal:setData()
    self.shots = self:getShots()
    self.shotsOnGoal = self:getShotsOnGoal()
    self.goalkeeperSaves = self:getGoalkeeperSaves()
    self.inTheArea = self:getInTheArea()
    self.header = self:getHeader()
    self.rightFoot = self:getRightFoot()
    self.leftFoot = self:getLeftFoot()
end

---@see Root.getSimpleName
function MatchPlayerShotsOnGoal:getSimpleName()
    return "MatchPlayerShotsOnGoal"
end

---Reads total shots taken by the player from field index 1 (ignoring parity bit).
---@return integer
function MatchPlayerShotsOnGoal:getShots()
    return self:readBaseValueIgnoringParity(1)
end

---Reads shots on target taken by the player from the lower 7 bits (`% 128`) of field index 2.
---@return integer
function MatchPlayerShotsOnGoal:getShotsOnGoal()
    local byte1 = self.address:readFieldByIndex(2)
    return byte1 % 128
end

---Reads opposing goalkeeper saves against the player's shots across field indices 2 and 3 (parity-based bit pattern).
---@return integer
function MatchPlayerShotsOnGoal:getGoalkeeperSaves()
    return self:readBaseValueBasedOnParity(2, 3)
end

---Decodes shots taken by the player from inside the penalty box across bit-packed bytes at field indices 3 and 4.
---@return integer
function MatchPlayerShotsOnGoal:getInTheArea()
    local byte2 = self.address:readFieldByIndex(3)
    local byte3 = self.address:readFieldByIndex(4)

    local area_pattern = math.floor(byte2 / 32)
    local area_loops = byte3 % 16

    return (area_loops * 8) + area_pattern
end

---Reads headed shots taken by the player from the lower 6 bits (`% 64`) of field index 5.
---@return integer
function MatchPlayerShotsOnGoal:getHeader()
    local byte1 = self.address:readFieldByIndex(5)
    return byte1 % 64
end

---Reads right-footed shots taken by the player across field indices 5 and 6 (64-step bit pattern).
---@return integer
function MatchPlayerShotsOnGoal:getRightFoot()
    return self:readBaseValueBasedOnPattern64(5, 6)
end

---Reads left-footed shots taken by the player across field indices 6 and 7 (64-step bit pattern).
---@return integer
function MatchPlayerShotsOnGoal:getLeftFoot()
    return self:readBaseValueBasedOnPattern64(6, 7)
end

return MatchPlayerShotsOnGoal
end

package.preload["PlayerMatchStats"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")
local Math = require("Math")
local MatchPlayerPerformance = require("MatchPlayerPerformance")
local MatchPlayerHeatmap = require("MatchPlayerHeatmap")
local MatchPlayerCornerKick = require("MatchPlayerCornerKick")
local MatchPlayerDribbling = require("MatchPlayerDribbling")
local MatchPlayerFoulKicks = require("MatchPlayerFoulKicks")
local MatchPlayerFouls = require("MatchPlayerFouls")
local MatchPlayerPass = require("MatchPlayerPass")
local MatchPlayerPassesCut = require("MatchPlayerPassesCut")
local MatchPlayerPossessionZone = require("MatchPlayerPossessionZone")
local MatchPlayerScoreBoard = require("MatchPlayerScoreBoard")
local MatchPlayerShotsOnGoal = require("MatchPlayerShotsOnGoal")
local MatchPlayerGoalkeeper = require("MatchPlayerGoalkeeper")

---@class PlayerMatchStats : Data
---@field baseAddress HexAddress Base hexadecimal memory address for the individual player's match statistics struct.
---@field isGoalkeeper? boolean Optional flag; when `true`, initializes `matchGoalkeeper` statistics.
---@field matchGoalkeeper? MatchPlayerGoalkeeper Goalkeeper-specific statistics (only populated when `isGoalkeeper` is `true`).
---@field matchHeatmap MatchPlayerHeatmap 18-zone pitch heatmaps (play, shot, and possession zones).
---@field matchPerformance MatchPlayerPerformance Match rating (`0.0–10.0`), minutes played, and tactical position.
---@field matchCornerKick MatchPlayerCornerKick Corner kick statistics (total, left, right).
---@field matchDribbling MatchPlayerDribbling Dribbling count and distance covered.
---@field matchFoulKicks MatchPlayerFoulKicks Free kick breakdown (total, direct, indirect, passes, shots on goal).
---@field matchFouls MatchPlayerFouls Fouls committed, offsides, yellow cards, and red cards.
---@field matchPass MatchPlayerPass Passing statistics (total passes, crosses, completed passes).
---@field matchPassesCut MatchPlayerPassesCut Opponent passes intercepted.
---@field matchPossessionZone MatchPlayerPossessionZone Individual ball possession counter.
---@field matchScoreBoard MatchPlayerScoreBoard Scoring and assist breakdown (open-play goals, total goals, penalties, free kicks, assists).
---@field matchShotsOnGoal MatchPlayerShotsOnGoal Shooting breakdown (total, on target, saves, box shots, body part).
---Aggregates all individual match performance and statistical sub-schemas for a single player in PES 6.
local PlayerMatchStats = {}
PlayerMatchStats.__index = PlayerMatchStats

setmetatable(PlayerMatchStats, { __index = Data })

---Creates a new `PlayerMatchStats` instance and binds all individual player sub-schemas relative to `o.baseAddress`.
---@param o? table Initial table containing `baseAddress` and optional `isGoalkeeper` boolean.
---@return PlayerMatchStats
function PlayerMatchStats:new(o)
    o = o or {}
    setmetatable(o, self)

    if o.isGoalkeeper then
        o.matchGoalkeeper = Address:build(MatchPlayerGoalkeeper, o.baseAddress, Math.multiples(1, 8), Math.replicate(1, 8), 38)
    end

    o.matchHeatmap = Address:build(MatchPlayerHeatmap, o.baseAddress, { 0, 18, 36 }, { 1, 1, 1 }, -58)
    o.matchPerformance = Address:build(MatchPlayerPerformance, o.baseAddress, { 0, 1 }, { 1, 1 }, -2)
    o.matchCornerKick = Address:build(MatchPlayerCornerKick, o.baseAddress, { 0, 14, 15, 16 }, { 1, 1, 1, 1 }, 9)
    o.matchDribbling = Address:build(MatchPlayerDribbling, o.baseAddress, { 0, 5, 6 }, { 1, 1, 1 }, 31)
    o.matchFoulKicks = Address:build(MatchPlayerFoulKicks, o.baseAddress, { 0, 1, 2, 3 }, { 1, 1, 1, 1 }, 26)
    o.matchFouls = Address:build(MatchPlayerFouls, o.baseAddress, { 0, 1, 2, 3 }, { 1, 1, 1, 1 }, 20)
    o.matchPass = Address:build(MatchPlayerPass, o.baseAddress, { 0, 1, 2, 3 }, { 1, 1, 1, 1 }, 16)
    o.matchPassesCut = Address:build(MatchPlayerPassesCut, o.baseAddress, { 0 }, { 1 }, 30)
    o.matchPossessionZone = Address:build(MatchPlayerPossessionZone, o.baseAddress, { 0 }, { 2 })
    o.matchScoreBoard = Address:build(MatchPlayerScoreBoard, o.baseAddress, { 0, 1, 2, 3, 4 }, { 1, 1, 1, 1, 1 }, 2)
    o.matchShotsOnGoal = Address:build(MatchPlayerShotsOnGoal, o.baseAddress, { 0, 1, 2, 3, 4, 5, 6 }, { 1, 1, 1, 1, 1, 1, 1 }, 10)

    return o
end

---@see Data.setData
function PlayerMatchStats:setData()
    self:updateData()
end

---@see Root.getSimpleName
function PlayerMatchStats:getSimpleName()
    return "PlayerMatchStats"
end

return PlayerMatchStats
end

package.preload["TeamIndividualMatchDataList"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")
local Substitutions = require("Substitutions")
local PlayerMatchStats = require("PlayerMatchStats")

---@class TeamIndividualMatchDataList : Data
---@field baseAddress HexAddress Starting hexadecimal memory address for the team's first player (goalkeeper) individual stats block.
---@field side "home"|"away" Team side identifier used to query the team's substitution count from `Substitutions`.
---@field playersMatchStats PlayerMatchStats[] Ordered list of individual player match statistics (`11 + totalSubstitutions` entries, `104-byte` stride per player; index `1` is initialized as goalkeeper).
---Reads and structures individual match statistics for all participating players (starting XI plus substitutes) of a single team in PES 6.
local TeamIndividualMatchDataList = {}
TeamIndividualMatchDataList.__index = TeamIndividualMatchDataList

setmetatable(TeamIndividualMatchDataList, { __index = Data })

---Creates a new `TeamIndividualMatchDataList` instance.
---@param o? table Optional initial table containing `baseAddress` and `side`.
---@return TeamIndividualMatchDataList
function TeamIndividualMatchDataList:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function TeamIndividualMatchDataList:setData()
    Substitutions:setData()

    self.playersMatchStats = self:getPlayersMatchStats()
end

---@see Root.getSimpleName
function TeamIndividualMatchDataList:getSimpleName()
    return "TeamIndividualMatchDataList"
end

---Iterates over all participating players (`11 + totalSubstitutions`, spaced by `104 bytes` each) and builds their `PlayerMatchStats` instances.
---@return PlayerMatchStats[] arr List of populated `PlayerMatchStats` objects for the team.
function TeamIndividualMatchDataList:getPlayersMatchStats()
    local totalSubstitutions = 0

    if self.side == "home" and Substitutions.home then
        totalSubstitutions = Substitutions.home.totalSubstitutions
    elseif self.side == "away" and Substitutions.away then
        totalSubstitutions = Substitutions.away.totalSubstitutions
    end

    local totalPlayers = 11 + totalSubstitutions
    local actualAddress = self.baseAddress
    local arr = {}

    for i = 1, totalPlayers do
        if i == 1 then
            arr[i] = PlayerMatchStats:new({ baseAddress = actualAddress, isGoalkeeper = true })
        else
            arr[i] = PlayerMatchStats:new({ baseAddress = actualAddress })
        end

        arr[i]:setData()
        actualAddress = Address.add(actualAddress, 104)
    end

    return arr
end

return TeamIndividualMatchDataList
end

package.preload["MatchSummaryStats"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local Address = require("Address")
local Math = require("Math")
local MatchSummaryTeamStats = require("MatchSummaryTeamStats")

---@class MatchSummaryStats : Data
---@field home MatchSummaryTeamStats Aggregated match statistics for the home team.
---@field away MatchSummaryTeamStats Aggregated match statistics for the away team.
---Aggregated team-level match statistics container (shots, passes, possession, fouls, cards, etc.) for both teams.
local MatchSummaryStats = {}
MatchSummaryStats.__index = MatchSummaryStats

setmetatable(MatchSummaryStats, { __index = Data })

local offsets = Math.multiples(2, 15)
table.remove(offsets, 6)
table.insert(offsets, offsets[#offsets] + 1)

local offsetsHome = { table.unpack(offsets) }
table.insert(offsetsHome, offsetsHome[#offsetsHome] + 756067)

local offsetsAway = { table.unpack(offsets) }
table.insert(offsetsAway, offsetsAway[#offsetsAway] + 755312)

MatchSummaryStats.home = Address:build(MatchSummaryTeamStats, "01017B30", offsetsHome, Math.replicate(1, 16))
MatchSummaryStats.away = Address:build(MatchSummaryTeamStats, "01017E24", offsetsAway, Math.replicate(1, 16))

MatchSummaryStats.home.side = "home"
MatchSummaryStats.away.side = "away"

---@see Data.setData
function MatchSummaryStats:setData()
    if self.home then
        self.home:setData()
    end

    if self.away then
        self.away:setData()
    end
end

---@see Root.getSimpleName
function MatchSummaryStats:getSimpleName()
    return "MatchSummaryStats"
end

return MatchSummaryStats
end

package.preload["MatchSummaryTeamStats"] = function(...)
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")

---@class MatchSummaryTeamStats : Data
---@field address Address Memory address wrapper pointing to the team's match statistics struct.
---@field side "home"|"away" Team side identifier used to calculate relative stats like ball possession.
---@field goalsFirstHalf number Goals scored during the first half.
---@field goalsSecondHalf number Goals scored during the second half.
---@field goalsFirstExtraTime number Goals scored during the first period of extra time.
---@field goalsSecondExtraTime number Goals scored during the second period of extra time.
---@field goalsPenalties number Goals scored during the penalty shootout.
---@field goalsTotal number Total goals scored across regular and extra time (excludes shootout).
---@field shots number Total shot attempts taken by the team.
---@field shotsOnGoal number Shots directed on target.
---@field penalties number Penalty kicks awarded to the team during the match.
---@field freeKick number Free kicks awarded to the team.
---@field cornerKickLeft number Corner kicks taken from the left side.
---@field cornerKickRight number Corner kicks taken from the right side.
---@field fouls number Total fouls committed by the team.
---@field offside number Total offside calls against the team.
---@field yellowCards number Total yellow cards received by the team.
---@field redCards number Total red cards received by the team.
---@field ballPossession number Team ball possession percentage (0 to 100).
---Represents aggregated match statistics for a single team (home or away) in PES 6.
local MatchSummaryTeamStats = {}
MatchSummaryTeamStats.__index = MatchSummaryTeamStats

setmetatable(MatchSummaryTeamStats, { __index = Data })

---Creates a new `MatchSummaryTeamStats` instance.
---@param o? table Optional initial table containing `address` and `side` fields.
---@return MatchSummaryTeamStats
function MatchSummaryTeamStats:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchSummaryTeamStats:setData()
    self.goalsFirstHalf = self:getGoalsFirstHalf()
    self.goalsSecondHalf = self:getGoalsSecondHalf()
    self.goalsFirstExtraTime = self:getGoalsFirstExtraTime()
    self.goalsSecondExtraTime = self:getGoalsSecondExtraTime()
    self.goalsPenalties = self:getGoalsPenalties()
    self.goalsTotal = self:getGoalsTotal()
    self.shots = self:getShots()
    self.shotsOnGoal = self:getShotsOnGoal()
    self.penalties = self:getPenalties()
    self.freeKick = self:getFreeKick()
    self.cornerKickLeft = self:getCornerKickLeft()
    self.cornerKickRight = self:getCornerKickRight()
    self.fouls = self:getFouls()
    self.offside = self:getOffside()
    self.yellowCards = self:getYellowCards()
    self.redCards = self:getRedCards()
    self.ballPossession = self:getBallPossession()
end

---@see Root.getSimpleName
function MatchSummaryTeamStats:getSimpleName()
    return "MatchSummaryTeamStats"
end

---Reads goals scored in the first half (field index 1).
---@return number
function MatchSummaryTeamStats:getGoalsFirstHalf()
    return self.address:readFieldByIndex(1)
end

---Reads goals scored in the second half (field index 2).
---@return number
function MatchSummaryTeamStats:getGoalsSecondHalf()
    return self.address:readFieldByIndex(2)
end

---Reads goals scored in the first half of extra time (field index 3).
---@return number
function MatchSummaryTeamStats:getGoalsFirstExtraTime()
    return self.address:readFieldByIndex(3)
end

---Reads goals scored in the second half of extra time (field index 4).
---@return number
function MatchSummaryTeamStats:getGoalsSecondExtraTime()
    return self.address:readFieldByIndex(4)
end

---Reads total match goals excluding penalty shootouts (field index 5).
---@return number
function MatchSummaryTeamStats:getGoalsTotal()
    return self.address:readFieldByIndex(5)
end

---Reads goals scored in the penalty shootout (field index 6).
---@return number
function MatchSummaryTeamStats:getGoalsPenalties()
    return self.address:readFieldByIndex(6)
end

---Reads total shots taken (field index 7).
---@return number
function MatchSummaryTeamStats:getShots()
    return self.address:readFieldByIndex(7)
end

---Reads total penalties awarded during open play (field index 8).
---@return number
function MatchSummaryTeamStats:getPenalties()
    return self.address:readFieldByIndex(8)
end

---Reads shots on target (field index 9).
---@return number
function MatchSummaryTeamStats:getShotsOnGoal()
    return self.address:readFieldByIndex(9)
end

---Reads total fouls committed (field index 10).
---@return number
function MatchSummaryTeamStats:getFouls()
    return self.address:readFieldByIndex(10)
end

---Reads total offsides committed (field index 11).
---@return number
function MatchSummaryTeamStats:getOffside()
    return self.address:readFieldByIndex(11)
end

---Reads corner kicks taken from the left side (field index 12).
---@return number
function MatchSummaryTeamStats:getCornerKickLeft()
    return self.address:readFieldByIndex(12)
end

---Reads corner kicks taken from the right side (field index 13).
---@return number
function MatchSummaryTeamStats:getCornerKickRight()
    return self.address:readFieldByIndex(13)
end

---Reads yellow cards received (field index 14).
---@return number
function MatchSummaryTeamStats:getYellowCards()
    return self.address:readFieldByIndex(14)
end

---Reads red cards received (field index 15).
---@return number
function MatchSummaryTeamStats:getRedCards()
    return self.address:readFieldByIndex(15)
end

---Reads free kicks awarded (field index 16).
---@return number
function MatchSummaryTeamStats:getFreeKick()
    return self.address:readFieldByIndex(16)
end

---Calculates ball possession percentage (0-100) from memory address `pes6.exe+CD04BA` based on `self.side`.
---@return number
function MatchSummaryTeamStats:getBallPossession()
    local percentage = readByte("pes6.exe+CD04BA") or 0

    if self.side == "home" then
        return percentage
    elseif self.side == "away" then
        return 100 - percentage
    else
        return 0
    end
end

return MatchSummaryTeamStats
end

-- Entry point
---@diagnostic disable: duplicate-doc-field

local Data = require("Data")
local MatchSummaryStats = require("MatchSummaryStats")
local MatchDetails = require("MatchDetails")
local IndividualMatchData = require("IndividualMatchData")
local MatchTeams = require("MatchTeams")
local MatchPlayers = require("MatchPlayers")
local MatchStateReader = require("MatchStateReader")

---@class GameData : Data
---@field matchSummaryStats MatchSummaryStats
---@field matchDetails MatchDetails Detailed chronological match events (substitutions, goalscorers, cards, etc.).
---@field individualMatchData IndividualMatchData Per-player individual match performance and statistics for both teams.
---@field matchTeams MatchTeams Home and away team metadata and starting 11 lineups.
---@field matchPlayers MatchPlayers Active player rosters, slot indices, shirt numbers, and names.
---@field matchStateReader MatchStateReader Current match lifecycle phase, timers, and period flags.
---Root orchestrator and public entry point for the PES 6 Match Data API.
---Aggregates all match sub-schemas and exposes unified update (`updateData`) and serialization (`toJson`, `exportJson`) methods.
local GameData = {}
GameData.__index = GameData

setmetatable(GameData, { __index = Data })

GameData.matchSummaryStats = MatchSummaryStats
GameData.matchDetails = MatchDetails
GameData.individualMatchData = IndividualMatchData
GameData.matchTeams = MatchTeams
GameData.matchPlayers = MatchPlayers
GameData.matchStateReader = MatchStateReader

---Converts the entire match data tree into a plain Lua table, optionally stripping out
---internal `Address` metadata objects and `baseAddress` strings.
---@param includeAddresses? boolean If `true`, retains `Address` objects and `baseAddress` fields for memory debugging (defaults to `false`).
---@return table<string, any> cleanTable Plain Lua dictionary ready for inspection or JSON encoding.
function GameData:exportTable(includeAddresses)
    if not includeAddresses then
        self.addGlobalFilter(function(key, value)
            local isAddress = type(value) == "table" and value.getSimpleName and value:getSimpleName() == "Address"
            return isAddress or key == "baseAddress"
        end)
    end

    local result = self:toTable()
    self.clearGlobalFilters()

    return result
end

---Serializes the entire match data tree into a JSON string, optionally hiding internal `Address` metadata.
---@param pretty? boolean If `true`, formats the output with newlines and 4-space indentation.
---@param includeAddresses? boolean If `true`, retains `Address` objects and `baseAddress` fields for memory debugging (defaults to `false`).
---@return string jsonString Encoded JSON representation of the match state.
function GameData:exportJson(pretty, includeAddresses)
    if not includeAddresses then
        self.addGlobalFilter(function(key, value)
            local isAddress = type(value) == "table" and value.getSimpleName and value:getSimpleName() == "Address"
            return isAddress or key == "baseAddress"
        end)
    end

    local result = self:toJson(pretty)
    self.clearGlobalFilters()

    return result
end

---@see Root.getSimpleName
function GameData:getSimpleName()
    return "GameData"
end

return GameData