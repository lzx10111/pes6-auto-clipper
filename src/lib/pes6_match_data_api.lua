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
---@param index integer 1-based index matching entries in `self.offset` and `self.typeValue`.
---@return number|nil value The value read from memory, or `nil` if the index is out of bounds or unreadable.
function Address:readFieldByIndex(index)
    local typeValue = self.typeValue[index]
    local address = self:addOffsetToAddress(index)
    if typeValue == nil or address == nil then return nil end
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
local Data = require("Data")
local Address = require("Address")

---@diagnostic disable: duplicate-doc-field

---@class PlayerRosterEntry
---@field id integer Zero-based player index within the team (`0`–`31`).
---@field slotIndex integer Global slot index across both teams (`0`–`63`).
---@field shirtNumber integer Player jersey number (`1`-based).
---@field name string Clean null-terminated player name.

---@class MatchPlayers : Data
---@field home PlayerRosterEntry[] List of registered players for the home team.
---@field away PlayerRosterEntry[] List of registered players for the away team.
---Reads and stores the active home and away team player rosters (ID, slot, shirt number, and name) from game memory.
local MatchPlayers = {
    home = {},
    away = {}
}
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
---@param playerId integer Zero-based player index within the team.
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
---@field phase string Current match phase identifier from `MatchStateReader.Phases`.
---@field isMatchActive boolean Whether gameplay is actively running (clock ticking and within match duration bounds).
---@field isInterval boolean Whether the match is currently in a half-time / interval menu screen.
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

function MatchStateReader:getPreMatchMenuState()
    return readByte("pes6.exe+A8634C")
end

function MatchStateReader:getMatchTimer()
    return readInteger("pes6.exe+37E098C")
end

function MatchStateReader:getInMatch()
    return readByte("pes6.exe+36635CC")
end

function MatchStateReader:getPeriodIndicator()
    return readByte("pes6.exe+37E148D")
end

function MatchStateReader:getTimeScaleFactor()
    return readFloat("pes6.exe+37E147C")
end

function MatchStateReader:getEngineClockState()
    return readByte("pes6.exe+C104F4")
end

function MatchStateReader:getFirstHalfEnd()
    return readByte("pes6.exe+3689F3F")
end

function MatchStateReader:getSecondHalfEnd()
    return readByte("pes6.exe+3689F40")
end

function MatchStateReader:getExtraTimeFirstHalfEnd()
    return readByte("pes6.exe+3689F41")
end

function MatchStateReader:getExtraTimeSecondHalfEnd()
    return readByte("pes6.exe+3689F42")
end

function MatchStateReader:getPenaltyShootoutEnd()
    return readByte("pes6.exe+3689F43")
end

function MatchStateReader:getFullTime()
    return readByte("pes6.exe+3689F44")
end

function MatchStateReader:getIntervalMenuState()
    return readByte("pes6.exe+CCF404")
end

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
    { from = Phases.PRE_MATCH, to = Phases.MATCH_START, flag = "preMatchMenuState", val = 1 },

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

---@param rule table
---@return boolean allowed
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

function MatchStateReader:getSimpleName()
    return "MatchStateReader"
end

return MatchStateReader
end

package.preload["MatchTeams"] = function(...)
local Data = require("Data")
local Address = require("Address")
local Substitutions = require("Substitutions")

---@diagnostic disable: duplicate-doc-field

---@class TeamMatchData
---@field name string Clean null-terminated team name read from memory.
---@field startingLineup integer[] Array of 11 starting player slot IDs for the team.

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

---Extracts the 11 starting lineup player slot IDs relative to the team's substitutions list base address (`-75` bytes).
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
local Data = require("Data")
local Address = require("Address")
local Antecedent = {}
Antecedent.__index = Antecedent

setmetatable(Antecedent, { __index = Data })

Antecedent.address = Address:new({
        address = "010D0691",
        typeValue = {1, 1},
        offset = {0, 1}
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

function Antecedent:getRecords()
    local address = self.address:addOffsetToAddress(2)
    local total = self:getTotal()

    return self:getDoubleArrayFromAddress(address, total, 3, 1, 3)
end

function Antecedent:getTotal()
    return self.address:readFieldByIndex(1)
end

return Antecedent

end

package.preload["CardRegistration"] = function(...)
local Data = require("Data")
local Address = require("Address")
local TeamCardList = require("TeamCardList")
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
local Data = require("Data")
local Address = require("Address")
local TeamGoalscorerList = require("TeamGoalscorerList")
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
local Data = require("Data")
local MatchCornerKick = {}
MatchCornerKick.__index = MatchCornerKick

setmetatable(MatchCornerKick, { __index = Data })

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

function MatchCornerKick:getCornerKickTotal()
    return self.address:readFieldByIndex(1)
end

function MatchCornerKick:getCornerKickLeft()
    return self.address:readFieldByIndex(2)
end

function MatchCornerKick:getCornerKickRight()
    return self.address:readFieldByIndex(3)
end

return MatchCornerKick

end

package.preload["MatchDetails"] = function(...)
local Data = require("Data")
local Antecedent = require("Antecedent")
local Goalscorers = require("Goalscorers")
local PossessionHistory = require("PossessionHistory")
local ShotsOnGoal = require("ShotsOnGoal")
local Substitutions = require("Substitutions")
local MatchResultsHome = require("MatchResultsHome")
local MatchResultsAway = require("MatchResultsAway")
local CardRegistration = require("CardRegistration")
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
local Data = require("Data")
local MatchDribbling = {}
MatchDribbling.__index = MatchDribbling

setmetatable(MatchDribbling, { __index = Data })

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

function MatchDribbling:getNumber()
    return self.address:readFieldByIndex(1)
end

function MatchDribbling:getDistanceTraveled()
    return self.address:readFieldByIndex(2)
end

return MatchDribbling

end

package.preload["MatchFoulKicks"] = function(...)
local Data = require("Data")
local MatchFoulKicks = {}
MatchFoulKicks.__index = MatchFoulKicks

setmetatable(MatchFoulKicks, { __index = Data })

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

function MatchFoulKicks:getNumberOfFoulKick()
    return self.address:readFieldByIndex(1)
end

function MatchFoulKicks:getDirectFoulKick()
    return self.address:readFieldByIndex(2)
end

function MatchFoulKicks:getPass()
    return self.address:readFieldByIndex(3)
end

function MatchFoulKicks:getShotsOnGoal()
    return self.address:readFieldByIndex(4)
end

function MatchFoulKicks:getIndirectFoulKick()
    return self.address:readFieldByIndex(5)
end

return MatchFoulKicks

end

package.preload["MatchFouls"] = function(...)
local Data = require("Data")
local MatchFouls = {}
MatchFouls.__index = MatchFouls

setmetatable(MatchFouls, { __index = Data })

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

function MatchFouls:getFouls()
    return self.address:readFieldByIndex(1)
end

function MatchFouls:getDirectFouls()
    return self.address:readFieldByIndex(2)
end

function MatchFouls:getIndirectFouls()
    return self.address:readFieldByIndex(3)
end

function MatchFouls:getOffside()
    return self:readBaseValueIgnoringParity2(4)
end

function MatchFouls:getYellowCards()
    return self:readBaseValueIgnoringParity8(5)
end

function MatchFouls:getRedCards()
    return self.address:readFieldByIndex(5) % 8
end

return MatchFouls
end

package.preload["MatchHeatmaps"] = function(...)
local Data = require("Data")
local Address = require("Address")
local Math = require("Math")
local MatchIntervalHeatmaps = require("MatchIntervalHeatmaps")
local MatchTacticalHeatmaps = require("MatchTacticalHeatmaps")

---@diagnostic disable: duplicate-doc-field

---@class MatchHeatmaps : Data
---@field matchTactical MatchTacticalHeatmaps Tactical heatmaps and set-piece positional records (throw-ins, free kicks).
---@field matchInterval MatchIntervalHeatmaps Interval-based match heatmaps segmented across 10 match periods.
---Container schema aggregating tactical positional heatmaps and interval-based heatmaps for a team.
local MatchHeatmaps = {}
MatchHeatmaps.__index = MatchHeatmaps

setmetatable(MatchHeatmaps, { __index = Data })

---Creates a new `MatchHeatmaps` instance, initializing its tactical and interval sub-schemas
---and automatically resolving home/away pointer offsets based on memory layout (`> 0x10D0DF0`).
---@param o? table Initial table containing `address` (`Address` instance pointing to heatmap offsets).
---@return MatchHeatmaps instance Initialized `MatchHeatmaps` object.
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
local Data = require("Data")
local MatchIntervalHeatmaps = {}
MatchIntervalHeatmaps.__index = MatchIntervalHeatmaps

setmetatable(MatchIntervalHeatmaps, { __index = Data })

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

function MatchIntervalHeatmaps:getInterval0to15()
    local address = self.address:addOffsetToAddress(1)
    return self:getArrayFromAddress(address, 48, 2, 1)
end

function MatchIntervalHeatmaps:getInterval15to30()
    local address = self.address:addOffsetToAddress(2)
    return self:getArrayFromAddress(address, 48, 2, 1)
end

function MatchIntervalHeatmaps:getInterval30to45()
    local address = self.address:addOffsetToAddress(3)
    return self:getArrayFromAddress(address, 48, 2, 1)
end

function MatchIntervalHeatmaps:getInterval45to60()
    local address = self.address:addOffsetToAddress(4)
    return self:getArrayFromAddress(address, 48, 2, 1)
end

function MatchIntervalHeatmaps:getInterval60to75()
    local address = self.address:addOffsetToAddress(5)
    return self:getArrayFromAddress(address, 48, 2, 1)
end

function MatchIntervalHeatmaps:getInterval75to90()
    local address = self.address:addOffsetToAddress(6)
    return self:getArrayFromAddress(address, 48, 2, 1)
end

function MatchIntervalHeatmaps:getInterval0to45()
    local address = self.address:addOffsetToAddress(7)
    return self:getArrayFromAddress(address, 48, 2, 1)
end

function MatchIntervalHeatmaps:getInterval45to90()
    local address = self.address:addOffsetToAddress(8)
    return self:getArrayFromAddress(address, 48, 2, 1)
end

function MatchIntervalHeatmaps:getInterval90to105()
    local address = self.address:addOffsetToAddress(9)
    return self:getArrayFromAddress(address, 48, 2, 1)
end

function MatchIntervalHeatmaps:getInterval105to120()
    local address = self.address:addOffsetToAddress(10)
    return self:getArrayFromAddress(address, 48, 2, 1)
end

return MatchIntervalHeatmaps
end

package.preload["MatchPass"] = function(...)
local Data = require("Data")
local MatchPass = {}
MatchPass.__index = MatchPass

setmetatable(MatchPass, { __index = Data })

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

function MatchPass:getPasses()
    return self.address:readFieldByIndex(1)
end

function MatchPass:getCrossPasses()
    return self.address:readFieldByIndex(2)
end

function MatchPass:getSuccesses()
    return self.address:readFieldByIndex(3)
end

return MatchPass

end

package.preload["MatchPassesCut"] = function(...)
local Data = require("Data")
local MatchPassesCut = {}
MatchPassesCut.__index = MatchPassesCut

setmetatable(MatchPassesCut, { __index = Data })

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

function MatchPassesCut:getNumberOfPassesCut()
    return self.address:readFieldByIndex(1)
end

return MatchPassesCut

end

package.preload["MatchPossessionZone"] = function(...)
local Data = require("Data")
local MatchPossessionZone = {}
MatchPossessionZone.__index = MatchPossessionZone

setmetatable(MatchPossessionZone, { __index = Data })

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

function MatchPossessionZone:getNumber()
    return self.address:readFieldByIndex(1)
end

return MatchPossessionZone

end

package.preload["MatchResultsAway"] = function(...)
local Data = require("Data")
local MatchStats = require("MatchStats")

MatchResultsAway = {}
MatchResultsAway.__index = MatchResultsAway

setmetatable(MatchResultsAway, { __index = Data })

MatchResultsAway.matchStats = MatchStats:new({baseAddress = "010D0D8C", side = "away"})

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
local Data = require("Data")
local MatchStats = require("MatchStats")

MatchResultsHome = {}
MatchResultsHome.__index = MatchResultsHome

setmetatable(MatchResultsHome, { __index = Data })

MatchResultsHome.matchStats = MatchStats:new({baseAddress = "010D0D50", side = "home"})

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
local Data = require("Data")
local MatchScoreBoard = {}
MatchScoreBoard.__index = MatchScoreBoard

setmetatable(MatchScoreBoard, { __index = Data })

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

function MatchScoreBoard:getGoals()
    return self.address:readFieldByIndex(1)
end

function MatchScoreBoard:getPenalties()
    return self.address:readFieldByIndex(2)
end

function MatchScoreBoard:getFoulKick()
    return self.address:readFieldByIndex(3)
end

function MatchScoreBoard:getAssists()
    return self.address:readFieldByIndex(4)
end

return MatchScoreBoard

end

package.preload["MatchShotsOnGoal"] = function(...)
local Data = require("Data")
local MatchShotsOnGoal = {}
MatchShotsOnGoal.__index = MatchShotsOnGoal

setmetatable(MatchShotsOnGoal, { __index = Data })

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

function MatchShotsOnGoal:getShots()
    return self.address:readFieldByIndex(1)
end

function MatchShotsOnGoal:getShotsOnGoal()
    return self.address:readFieldByIndex(2)
end

function MatchShotsOnGoal:getGoalkeeperSaves()
    return self.address:readFieldByIndex(3)
end

function MatchShotsOnGoal:getInTheArea()
    return self.address:readFieldByIndex(4)
end

function MatchShotsOnGoal:getHeader()
    return self.address:readFieldByIndex(5)
end

function MatchShotsOnGoal:getRightFoot()
    return self.address:readFieldByIndex(6)
end

function MatchShotsOnGoal:getLeftFoot()
    return self.address:readFieldByIndex(7)
end

return MatchShotsOnGoal

end

package.preload["MatchStats"] = function(...)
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
local MatchStats = {}
MatchStats.__index = MatchStats

setmetatable(MatchStats, { __index = Data })

function MatchStats:new(o)
    o = o or {}
    setmetatable(o, self)

    local offsetsHeatmap = {}

    if o.side == "home" then
        offsetsHeatmap = {134, 296}
    elseif o.side == "away" then
        offsetsHeatmap = {164, 1196}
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
local Data = require("Data")
local Math = require("Math")

local MatchTacticalHeatmaps = {}
MatchTacticalHeatmaps.__index = MatchTacticalHeatmaps

setmetatable(MatchTacticalHeatmaps, { __index = Data })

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

function MatchTacticalHeatmaps:getOffensiveZone()
    local address = self.address:addOffsetToAddress(1)
    return self:getArrayFromAddress(address, 18, 1, 1)
end

function MatchTacticalHeatmaps:getDefensiveZone()
    local address = self.address:addOffsetToAddress(2)
    return self:getArrayFromAddress(address, 18, 1, 1)
end

function MatchTacticalHeatmaps:prepareArrowsAddress(countAddr, arrayAddr)
    local totalCount = countAddr:readFieldByIndex(1) or 0
    local visibleCount = Math.clamp(totalCount, 0, 10)
    local totalFloats = visibleCount * 4

    arrayAddr.offset = Math.multiples(4, totalFloats)
    arrayAddr.typeValue = Math.replicate(5, totalFloats)

    return totalCount
end

function MatchTacticalHeatmaps:getThrowInCount()
    return self:prepareArrowsAddress(self.throwInCountAddr, self.throwInArrayAddr)
end

function MatchTacticalHeatmaps:getFreeKickCount()
    return self:prepareArrowsAddress(self.freeKickCountAddr, self.freeKickArrayAddr)
end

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

function MatchTacticalHeatmaps:getThrowIn()
    return self:readPreparedArrows(self.throwInArrayAddr)
end

function MatchTacticalHeatmaps:getFreeKick()
    return self:readPreparedArrows(self.freeKickArrayAddr)
end

return MatchTacticalHeatmaps
end

package.preload["PossessionHistory"] = function(...)
local Data = require("Data")
local Address = require("Address")
local TeamPossessionHistory = require("TeamPossessionHistory")
local PossessionHistoryArea = require("PossessionHistoryArea")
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
local Data = require("Data")
local PossessionHistoryArea = {}
PossessionHistoryArea.__index = PossessionHistoryArea

setmetatable(PossessionHistoryArea, { __index = Data })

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

function PossessionHistoryArea:getArea()
    return self:getArrayFromAddress(self.address:addOffsetToAddress(1), 480, 2, 2)
end

return PossessionHistoryArea
end

package.preload["ShotsOnGoal"] = function(...)
local Data = require("Data")
local Address = require("Address")
local TeamShotsOnGoal = require("TeamShotsOnGoal")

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
local Data = require("Data")
local TeamSubstitutionsList = require("TeamSubstitutionsList")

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
local Data = require("Data")
local TeamCardListItem = require("TeamCardListItem")
local TeamCardList = {}
TeamCardList.__index = TeamCardList

setmetatable(TeamCardList, { __index = Data })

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

function TeamCardList:getTotalCards()
    return self.address:readFieldByIndex(1)
end

function TeamCardList:getCards()
    return self:getDoubleArrayFromAddress(self.address.address, self:getTotalCards(), 4, 1, 3)
end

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
local Data = require("Data")
local TeamCardListItem = {}
TeamCardListItem.__index = TeamCardListItem

setmetatable(TeamCardListItem, { __index = Data })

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
local Data = require("Data")
local TeamGoalscorerItem = {}
TeamGoalscorerItem.__index = TeamGoalscorerItem

setmetatable(TeamGoalscorerItem, { __index = Data })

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
local Data = require("Data")
local TeamGoalscorerItem = require("TeamGoalscorerItem")
local TeamGoalscorerList = {}
TeamGoalscorerList.__index = TeamGoalscorerList

setmetatable(TeamGoalscorerList, { __index = Data })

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

function TeamGoalscorerList:getScorersCount()
    return self.address:readFieldByIndex(1)
end

function TeamGoalscorerList:getPlayers()
    return self:getArrayFromAddress(self.address:addOffsetToAddress(2), self.scorersCount, 1, 1)
end

function TeamGoalscorerList:getGoalCounts()
    return self:getArrayFromAddress(self.address:addOffsetToAddress(3), self.scorersCount, 1, 1)
end

function TeamGoalscorerList:getMinutes()
    local address = self.address:addOffsetToAddress(4)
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
local Data = require("Data")
local TeamPossessionHistory = {}
TeamPossessionHistory.__index = TeamPossessionHistory

setmetatable(TeamPossessionHistory, { __index = Data })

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

function TeamPossessionHistory:getPercentages()
    return self:getArrayFromAddress(self.address:addOffsetToAddress(1), 10, 1, 1)
end

function TeamPossessionHistory:getHistory()
    return self:getArrayFromAddress(self.address:addOffsetToAddress(2), 60, 2, 1)
end

return TeamPossessionHistory
end

package.preload["TeamShotsOnGoal"] = function(...)
local Data = require("Data")
local Address = require("Address")

local TeamShotsOnGoal = {}
TeamShotsOnGoal.__index = TeamShotsOnGoal

setmetatable(TeamShotsOnGoal, { __index = Data })

local SIDE_TO_TEAM_FLAG = {
    home = 0,
    away = 1
}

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
local Data = require("Data")
local Address = require("Address")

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
local Data = require("Data")
local TeamIndividualMatchDataList = require("TeamIndividualMatchDataList")

local IndividualMatchData = {
    home = {},
    away = {}
}
IndividualMatchData.__index = IndividualMatchData

setmetatable(IndividualMatchData, { __index = Data })

IndividualMatchData.home = TeamIndividualMatchDataList:new({baseAddress = "010CF63E", side = "home"})
IndividualMatchData.away = TeamIndividualMatchDataList:new({baseAddress = "010CFD8E", side = "away"})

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
local Data = require("Data")
local MatchPlayerCornerKick = {}
MatchPlayerCornerKick.__index = MatchPlayerCornerKick

setmetatable(MatchPlayerCornerKick, { __index = Data })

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

function MatchPlayerCornerKick:getCornerKickTotal()
    return self:readBaseValueIgnoringParity2(1)
end

function MatchPlayerCornerKick:getCornerKickLeft()
    return self:readBaseValueBasedOnPattern64(3, 4)
end

function MatchPlayerCornerKick:getCornerKickRight()
    return self:readBaseValueBasedOnParity(2, 3)
end

return MatchPlayerCornerKick
end

package.preload["MatchPlayerDribbling"] = function(...)
local Data = require("Data")
local MatchPlayerDribbling = {}
MatchPlayerDribbling.__index = MatchPlayerDribbling

setmetatable(MatchPlayerDribbling, { __index = Data })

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

function MatchPlayerDribbling:getNumber()
    return self.address:readFieldByIndex(1)
end

function MatchPlayerDribbling:getDistanceTraveled()
    return self:readBaseValueBasedOnFloatPattern(2, 3)
end

return MatchPlayerDribbling
end

package.preload["MatchPlayerFoulKicks"] = function(...)
local Data = require("Data")
local MatchPlayerFoulKicks = {}
MatchPlayerFoulKicks.__index = MatchPlayerFoulKicks

setmetatable(MatchPlayerFoulKicks, { __index = Data })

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

function MatchPlayerFoulKicks:getNumberOfFoulKick()
    return self:readBaseValueIgnoringParity(1)
end

function MatchPlayerFoulKicks:getDirectFoulKick()
    return self:readBaseValueIgnoringParity(2)
end

function MatchPlayerFoulKicks:getPass()
    return self:readBaseValueBasedOnParity(2, 3)
end

function MatchPlayerFoulKicks:getShotsOnGoal()
    return self:readBaseValueBasedOnPattern32(3, 4)
end

function MatchPlayerFoulKicks:getIndirectFoulKick()
    return self:readBaseValueIgnoringParity8(4)
end

return MatchPlayerFoulKicks
end

package.preload["MatchPlayerFouls"] = function(...)
local Data = require("Data")
local Bit = require("Bit")
local MatchPlayerFouls = {}
MatchPlayerFouls.__index = MatchPlayerFouls

setmetatable(MatchPlayerFouls, { __index = Data })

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

function MatchPlayerFouls:getFouls()
    return self:readBaseValueIgnoringParity2(1)
end

function MatchPlayerFouls:getDirectFouls()
    return self.address:readFieldByIndex(2)
end

function MatchPlayerFouls:getIndirectFouls()
    local byte1 = self.address:readFieldByIndex(3)
    if not byte1 then return 0 end

    if byte1 >= 0x80 then
        return byte1 - 0x80
    else
        return byte1
    end
end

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

function MatchPlayerFouls:getYellowCards()
    local byte1 = self.address:readFieldByIndex(4)
    if not byte1 then return 0 end
    return Bit.rshift(Bit.band(byte1, 0xF0), 4)
end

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
local Data = require("Data")
local MatchPlayerGoalkeeper = {}
MatchPlayerGoalkeeper.__index = MatchPlayerGoalkeeper

setmetatable(MatchPlayerGoalkeeper, { __index = Data })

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

function MatchPlayerGoalkeeper:getShotsOnGoalInArea()
    return self.address:readFieldByIndex(1)
end

function MatchPlayerGoalkeeper:getShotsOnGoalOutArea()
    return self.address:readFieldByIndex(2)
end

function MatchPlayerGoalkeeper:getMissedShotsInArea()
    return self.address:readFieldByIndex(3)
end

function MatchPlayerGoalkeeper:getMissedShotsOutArea()
    return self.address:readFieldByIndex(4)
end

function MatchPlayerGoalkeeper:getSavesInArea()
    return self.address:readFieldByIndex(5)
end

function MatchPlayerGoalkeeper:getSavesOutArea()
    return self.address:readFieldByIndex(6)
end

function MatchPlayerGoalkeeper:getClearances()
    return self.address:readFieldByIndex(7)
end

function MatchPlayerGoalkeeper:getGoalKicks()
    return self.address:readFieldByIndex(8)
end

function MatchPlayerGoalkeeper:getShotsOnGoal()
    return self:getShotsOnGoalInArea() + self:getShotsOnGoalOutArea()
end

function MatchPlayerGoalkeeper:getMissedShots()
    return self:getMissedShotsInArea() + self:getMissedShotsOutArea()
end

function MatchPlayerGoalkeeper:getSaves()
    return self:getSavesInArea() + self:getSavesOutArea()
end

function MatchPlayerGoalkeeper:getOpponentShots()
    return self:getShotsOnGoal() + self:getMissedShots()
end

return MatchPlayerGoalkeeper
end

package.preload["MatchPlayerHeatmap"] = function(...)
local Data = require("Data")
local MatchPlayerHeatmap = {}
MatchPlayerHeatmap.__index = MatchPlayerHeatmap

setmetatable(MatchPlayerHeatmap, { __index = Data })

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

function MatchPlayerHeatmap:getPlayZone()
    local address = self.address:addOffsetToAddress(1)
    return self:getArrayFromAddress(address, 18, 1, 1)
end

function MatchPlayerHeatmap:getShotZone()
    local address = self.address:addOffsetToAddress(2)
    return self:getArrayFromAddress(address, 18, 1, 1)
end

function MatchPlayerHeatmap:getPossessionZone()
    local address = self.address:addOffsetToAddress(3)
    return self:getArrayFromAddress(address, 18, 1, 1)
end

return MatchPlayerHeatmap
end

package.preload["MatchPlayerPass"] = function(...)
local Data = require("Data")
local MatchPlayerPass = {}
MatchPlayerPass.__index = MatchPlayerPass

setmetatable(MatchPlayerPass, { __index = Data })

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

function MatchPlayerPass:getPasses()
    return self:readBaseValueBasedOnPattern64(1, 2)
end

function MatchPlayerPass:getCrossPasses()
    return self:readBaseValueIgnoringParity4(4)
end

function MatchPlayerPass:getSuccesses()
    return self.address:readFieldByIndex(3)
end

return MatchPlayerPass
end

package.preload["MatchPlayerPassesCut"] = function(...)
local Data = require("Data")
local MatchPlayerPassesCut = {}
MatchPlayerPassesCut.__index = MatchPlayerPassesCut

setmetatable(MatchPlayerPassesCut, { __index = Data })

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

function MatchPlayerPassesCut:getNumberOfPassesCut()
    return self.address:readFieldByIndex(1)
end

return MatchPlayerPassesCut
end

package.preload["MatchPlayerPerformance"] = function(...)
local Data = require("Data")
local MatchPlayerPerformance = {}
MatchPlayerPerformance.__index = MatchPlayerPerformance

setmetatable(MatchPlayerPerformance, { __index = Data })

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

function MatchPlayerPerformance:getClassification()
    local byte1 = self.address:readFieldByIndex(1)

    if byte1 == 0xF5 then
        return 0
    end

    return (byte1 & 0x0F) / 2
end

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

function MatchPlayerPerformance:getPosition()
    local byte1 = self.address:readFieldByIndex(2)
    return (byte1 >> 4) & 0x0F
end

return MatchPlayerPerformance
end

package.preload["MatchPlayerPossessionZone"] = function(...)
local Data = require("Data")
local MatchPlayerPossessionZone = {}
MatchPlayerPossessionZone.__index = MatchPlayerPossessionZone

setmetatable(MatchPlayerPossessionZone, { __index = Data })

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

function MatchPlayerPossessionZone:getNumber()
    return self.address:readFieldByIndex(1)
end

return MatchPlayerPossessionZone
end

package.preload["MatchPlayerScoreBoard"] = function(...)
local Data = require("Data")
local MatchScoreBoard = {}
MatchScoreBoard.__index = MatchScoreBoard

setmetatable(MatchScoreBoard, { __index = Data })

function MatchScoreBoard:new(o)
    o = o or {}
    setmetatable(o, self)

    return o
end

---@see Data.setData
function MatchScoreBoard:setData()
    self.goals = self:getGoals()
    self.totalGoals = self:getTotalGoals()
    self.penalties = self:getPenalties()
    self.foulKick = self:getFoulKick()
    self.assists = self:getAssists()
end

---@see Root.getSimpleName
function MatchScoreBoard:getSimpleName()
    return "MatchScoreBoard"
end

function MatchScoreBoard:getGoals()
    return self:readBaseValueIgnoringParity(1)
end

function MatchScoreBoard:getTotalGoals()
    return self:readBaseValueIgnoringParity(2)
end

function MatchScoreBoard:getPenalties()
    return self:readBaseValueIgnoringParity8(3)
end

function MatchScoreBoard:getFoulKick()
    return self:readBaseValueIgnoringParity2(4)
end

function MatchScoreBoard:getAssists()
    return self:readBaseValueIgnoringParity4(5)
end

return MatchScoreBoard
end

package.preload["MatchPlayerShotsOnGoal"] = function(...)
local Data = require("Data")
local MatchPlayerShotsOnGoal = {}
MatchPlayerShotsOnGoal.__index = MatchPlayerShotsOnGoal

setmetatable(MatchPlayerShotsOnGoal, { __index = Data })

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

function MatchPlayerShotsOnGoal:getShots()
    return self:readBaseValueIgnoringParity(1)
end

function MatchPlayerShotsOnGoal:getShotsOnGoal()
    local byte1 = self.address:readFieldByIndex(2)
    return byte1 % 128
end

function MatchPlayerShotsOnGoal:getGoalkeeperSaves()
    return self:readBaseValueBasedOnParity(2, 3)
end

function MatchPlayerShotsOnGoal:getInTheArea()
    local byte2 = self.address:readFieldByIndex(3)
    local byte3 = self.address:readFieldByIndex(4)

    local area_pattern = math.floor(byte2 / 32)
    local area_loops = byte3 % 16

    return (area_loops * 8) + area_pattern
end

function MatchPlayerShotsOnGoal:getHeader()
    local byte1 = self.address:readFieldByIndex(5)
    return byte1 % 64
end

function MatchPlayerShotsOnGoal:getRightFoot()
    return self:readBaseValueBasedOnPattern64(5, 6)
end

function MatchPlayerShotsOnGoal:getLeftFoot()
    return self:readBaseValueBasedOnPattern64(6, 7)
end

return MatchPlayerShotsOnGoal
end

package.preload["PlayerMatchStats"] = function(...)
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
local PlayerMatchStats = {}
PlayerMatchStats.__index = PlayerMatchStats

setmetatable(PlayerMatchStats, { __index = Data })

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
local Data = require("Data")
local Address = require("Address")
local Substitutions = require("Substitutions")
local PlayerMatchStats = require("PlayerMatchStats")

local TeamIndividualMatchDataList = {}
TeamIndividualMatchDataList.__index = TeamIndividualMatchDataList

setmetatable(TeamIndividualMatchDataList, { __index = Data })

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
local Data = require("Data")
local Address = require("Address")
local Math = require("Math")
local MatchSummaryTeamStats = require("MatchSummaryTeamStats")

local MatchSummaryStats = {
    home = {},
    away = {}
}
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
local Data = require("Data")
local MatchSummaryTeamStats = {}
MatchSummaryTeamStats.__index = MatchSummaryTeamStats

setmetatable(MatchSummaryTeamStats, { __index = Data })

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

function MatchSummaryTeamStats:getGoalsFirstHalf()
    return self.address:readFieldByIndex(1)
end

function MatchSummaryTeamStats:getGoalsSecondHalf()
    return self.address:readFieldByIndex(2)
end

function MatchSummaryTeamStats:getGoalsFirstExtraTime()
    return self.address:readFieldByIndex(3)
end

function MatchSummaryTeamStats:getGoalsSecondExtraTime()
    return self.address:readFieldByIndex(4)
end

function MatchSummaryTeamStats:getGoalsTotal()
    return self.address:readFieldByIndex(5)
end

function MatchSummaryTeamStats:getGoalsPenalties()
    return self.address:readFieldByIndex(6)
end

function MatchSummaryTeamStats:getShots()
    return self.address:readFieldByIndex(7)
end

function MatchSummaryTeamStats:getPenalties()
    return self.address:readFieldByIndex(8)
end

function MatchSummaryTeamStats:getShotsOnGoal()
    return self.address:readFieldByIndex(9)
end

function MatchSummaryTeamStats:getFouls()
    return self.address:readFieldByIndex(10)
end

function MatchSummaryTeamStats:getOffside()
    return self.address:readFieldByIndex(11)
end

function MatchSummaryTeamStats:getCornerKickLeft()
    return self.address:readFieldByIndex(12)
end

function MatchSummaryTeamStats:getCornerKickRight()
    return self.address:readFieldByIndex(13)
end

function MatchSummaryTeamStats:getYellowCards()
    return self.address:readFieldByIndex(14)
end

function MatchSummaryTeamStats:getRedCards()
    return self.address:readFieldByIndex(15)
end

function MatchSummaryTeamStats:getFreeKick()
    return self.address:readFieldByIndex(16)
end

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
local Data = require("Data")
local MatchSummaryStats = require("MatchSummaryStats")
local MatchDetails = require("MatchDetails")
local IndividualMatchData = require("IndividualMatchData")
local MatchTeams = require("MatchTeams")
local MatchPlayers = require("MatchPlayers")
local MatchStateReader = require("MatchStateReader")

---@diagnostic disable: duplicate-doc-field

---@class GameData : Data
---@field matchSummaryStats MatchSummaryStats Aggregated team-level match statistics (shots, passes, possession, fouls, etc.).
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