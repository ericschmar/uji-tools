-- Stdio MCP server exposing the spec-graph tools to Claude Code. Speaks
-- newline-delimited JSON-RPC 2.0 on stdin and stdout; diagnostics go to stderr.
local script_dir = arg and arg[0] and arg[0]:match("^(.*)/[^/]*$") or "."
package.path = script_dir .. "/lua/?.lua;" .. script_dir .. "/../uji-spec-graph/lua/?.lua;" .. package.path

local json = require("json")
local host = require("host")
local core = require("spec_graph.core")

local PROTOCOL = "2024-11-05"
local SERVER = { name = "spec-graph", version = "0.1.0" }

core.configure(host)

local function reply(id, result)
    io.stdout:write(json.encode({ jsonrpc = "2.0", id = id, result = result }), "\n")
    io.stdout:flush()
end

local function reply_error(id, code, message)
    io.stdout:write(json.encode({ jsonrpc = "2.0", id = id, error = { code = code, message = message } }), "\n")
    io.stdout:flush()
end

local function tool_list()
    local tools = {}
    for _, definition in ipairs(core.definitions) do
        tools[#tools + 1] = {
            name = definition.name,
            description = definition.description,
            inputSchema = definition.parameters,
            annotations = { title = definition.label, readOnlyHint = not core.WRITING[definition.name] },
        }
    end
    return tools
end

local function call_tool(params)
    local name = params and params.name
    local known = false
    for _, definition in ipairs(core.definitions) do
        if definition.name == name then known = true end
    end
    if not known then return nil, "Unknown tool: " .. tostring(name) end
    local text = core.run(name, params.arguments or {})
    return { content = { { type = "text", text = text } }, isError = text:sub(1, 6) == "Error:" }
end

local handlers = {
    initialize = function(params)
        return { protocolVersion = params and params.protocolVersion or PROTOCOL, capabilities = { tools = {} }, serverInfo = SERVER }
    end,
    ["tools/list"] = function()
        return { tools = tool_list() }
    end,
    ["tools/call"] = call_tool,
    ping = function() return {} end,
}

for line in io.lines() do
    if line:match("%S") then
        local ok, request = pcall(json.decode, line)
        if not ok or type(request) ~= "table" then
            io.stderr:write("spec-graph: bad JSON: ", tostring(request), "\n")
        elseif request.id ~= nil then
            local handler = handlers[request.method]
            if not handler then
                reply_error(request.id, -32601, "Method not found: " .. tostring(request.method))
            else
                local result, err = handler(request.params)
                if result then
                    reply(request.id, result)
                else
                    reply_error(request.id, -32602, err)
                end
            end
        end
    end
end
