-- JSON encoding and decoding for the MCP stdio transport. Decoded nulls are
-- dropped so object fields read as absent and arrays stay dense.
local M = {}

local ESCAPES = {
    ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f",
    ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t",
}
local UNESCAPES = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }

local function encode_string(text)
    return '"' .. (text:gsub('[%c"\\]', function(char)
        return ESCAPES[char] or string.format("\\u%04x", char:byte())
    end)) .. '"'
end

local function is_array(value)
    local count = 0
    for key in pairs(value) do
        if math.type(key) ~= "integer" or key < 1 then return false end
        count = count + 1
    end
    return count > 0 and count == #value
end

local function encode(value)
    local kind = type(value)
    if value == nil then return "null" end
    if kind == "string" then return encode_string(value) end
    if kind == "boolean" then return tostring(value) end
    if kind == "number" then
        if math.type(value) == "integer" then return tostring(value) end
        return string.format("%.14g", value)
    end
    if kind ~= "table" then return "null" end
    local parts = {}
    if is_array(value) then
        for _, item in ipairs(value) do parts[#parts + 1] = encode(item) end
        return "[" .. table.concat(parts, ",") .. "]"
    end
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = tostring(key) end
    table.sort(keys)
    for _, key in ipairs(keys) do parts[#parts + 1] = encode_string(key) .. ":" .. encode(value[key]) end
    return "{" .. table.concat(parts, ",") .. "}"
end
M.encode = encode

local function fail(index, message)
    error(string.format("JSON error at %d: %s", index, message), 0)
end

local function skip(text, index)
    return text:find("[^ \t\r\n]", index) or #text + 1
end

local function parse_string(text, index)
    if text:sub(index, index) ~= '"' then fail(index, "expected string") end
    local out, position = {}, index + 1
    while true do
        local plain = text:match('^[^"\\]+', position)
        if plain then
            out[#out + 1] = plain
            position = position + #plain
        end
        local char = text:sub(position, position)
        if char == "" then fail(position, "unterminated string") end
        if char == '"' then return table.concat(out), position + 1 end
        local code = text:sub(position + 1, position + 1)
        if code == "u" then
            local value = tonumber(text:sub(position + 2, position + 5), 16)
            if not value then fail(position, "bad unicode escape") end
            position = position + 6
            if value >= 0xD800 and value <= 0xDBFF and text:sub(position, position + 1) == "\\u" then
                local low = tonumber(text:sub(position + 2, position + 5), 16)
                if low and low >= 0xDC00 and low <= 0xDFFF then
                    value = 0x10000 + (value - 0xD800) * 0x400 + (low - 0xDC00)
                    position = position + 6
                end
            end
            out[#out + 1] = utf8.char(value)
        else
            if not UNESCAPES[code] then fail(position, "bad escape") end
            out[#out + 1] = UNESCAPES[code]
            position = position + 2
        end
    end
end

local parse

local function parse_object(text, index)
    local object = {}
    index = skip(text, index + 1)
    if text:sub(index, index) == "}" then return object, index + 1 end
    while true do
        local key, value
        key, index = parse_string(text, skip(text, index))
        index = skip(text, index)
        if text:sub(index, index) ~= ":" then fail(index, "expected ':'") end
        value, index = parse(text, index + 1)
        object[key] = value
        index = skip(text, index)
        local separator = text:sub(index, index)
        index = index + 1
        if separator == "}" then return object, index end
        if separator ~= "," then fail(index, "expected ',' or '}'") end
    end
end

local function parse_array(text, index)
    local items = {}
    index = skip(text, index + 1)
    if text:sub(index, index) == "]" then return items, index + 1 end
    while true do
        local value
        value, index = parse(text, index)
        if value ~= nil then items[#items + 1] = value end
        index = skip(text, index)
        local separator = text:sub(index, index)
        index = index + 1
        if separator == "]" then return items, index end
        if separator ~= "," then fail(index, "expected ',' or ']'") end
        index = skip(text, index)
    end
end

function parse(text, index)
    index = skip(text, index)
    local char = text:sub(index, index)
    if char == "{" then return parse_object(text, index) end
    if char == "[" then return parse_array(text, index) end
    if char == '"' then return parse_string(text, index) end
    if text:sub(index, index + 3) == "true" then return true, index + 4 end
    if text:sub(index, index + 4) == "false" then return false, index + 5 end
    if text:sub(index, index + 3) == "null" then return nil, index + 4 end
    local number = text:match("^-?%d+%.?%d*[eE]?[-+]?%d*", index)
    if number and tonumber(number) then return tonumber(number), index + #number end
    fail(index, "unexpected character")
end

function M.decode(text)
    local value, index = parse(text, 1)
    if skip(text, index) <= #text then fail(index, "trailing characters") end
    return value
end

return M
