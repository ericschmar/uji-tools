-- Claude Code hook for the spec-graph pack. Reads the hook event as JSON on
-- stdin and writes a decision or context to stdout. Run as:
--   lua hooks.lua
-- Events:
--   SessionStart, UserPromptSubmit: print the spec rule as context.
--   PreToolUse: deny spec_* mutations while plan mode is on, and remind the
--     model to use spec_update when a spec's frontmatter is edited by hand.
local script_dir = arg and arg[0] and arg[0]:match("^(.*)/[^/]*$") or "."
package.path = script_dir .. "/lua/?.lua;" .. script_dir .. "/../uji-spec-graph/lua/?.lua;" .. package.path

local json = require("json")
local core = require("spec_graph.core")
local model = require("spec_graph.model")

local WRITING_TOOLS = {
    spec_create = true, spec_update = true, spec_delete = true,
    ["mcp__spec-graph__spec_create"] = true, ["mcp__spec-graph__spec_update"] = true, ["mcp__spec-graph__spec_delete"] = true,
}

local function emit(value)
    io.stdout:write(json.encode(value), "\n")
end

local function is_spec_file(path)
    if type(path) ~= "string" or path:sub(-3) ~= ".md" then return false end
    local file = io.open(path, "rb")
    if not file then return false end
    local content = file:read("a") or ""
    file:close()
    return model.is_spec(model.parse_file(content))
end

local function handle_pre_tool_use(event)
    local name = event.tool_name or ""
    if WRITING_TOOLS[name] and event.permission_mode == "plan" then
        emit({
            hookSpecificOutput = {
                hookEventName = "PreToolUse",
                permissionDecision = "deny",
                permissionDecisionReason = "Spec mutations are unavailable in plan mode.",
            },
        })
        return
    end
    local input = event.tool_input or {}
    if name == "Write" or name == "Edit" or name == "MultiEdit" then
        local target = input.file_path
        if is_spec_file(target) then
            io.stdout:write("This file is a spec. Change its frontmatter with spec_update and its prose with Edit; run spec_validate afterward.\n")
        end
    end
end

local stdin = io.read("a") or ""
local ok, event = pcall(json.decode, stdin)
if not ok or type(event) ~= "table" then
    io.stderr:write("spec-graph hook: bad input: ", tostring(event), "\n")
    os.exit(0)
end

local name = event.hook_event_name
if name == "SessionStart" or name == "UserPromptSubmit" then
    io.stdout:write(core.RULE, "\n")
elseif name == "PreToolUse" then
    handle_pre_tool_use(event)
end
os.exit(0)
