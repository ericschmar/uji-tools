local core = require("spec_graph.core")

local M = {}

local function project_root()
    local ok, info = pcall(uji.session.info)
    if ok and type(info) == "table" and type(info.directory) == "string" and info.directory ~= "" then
        return (info.directory:gsub("/+$", ""))
    end
    return uji.os.cwd()
end

local function bind_host()
    core.configure({
        list = uji.fs.list,
        read = uji.fs.read,
        write = uji.fs.write,
        regex = uji.regex,
        root = project_root,
        message = uji.message,
    })
end

function M.setup()
    bind_host()
    for _, definition in ipairs(core.definitions) do
        local name = definition.name
        uji.tool.add(name, {
            description = definition.description,
            parameters = definition.parameters,
            policy = core.WRITING[name] and "ask" or "allow",
            subject = function(args) return args.path or args.id or args.root or args.pattern or name end,
            path = name == "spec_create",
            display = { label = definition.label },
            run = function(args) return core.run(name, args) end,
        })
    end

    uji.context.add("uji-spec-graph", function() return core.RULE end)
    uji.on("before_tool", function(event)
        local planmode = package.loaded["planmode"]
        if core.WRITING[event.name] and planmode and planmode.active and planmode.active() then
            return { deny = "Spec mutations are unavailable in plan mode." }
        end
    end, { name = "spec-graph-planmode", priority = 5 })
end

M._handlers = core._handlers

return M
