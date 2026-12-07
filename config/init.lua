-- uji runs this file when it starts. It replaces the default config, so the
-- next line brings the default keys and tool rules back.
require("uji.builtin.defaults")

-- Packs hold optional features. /sync updates them.
uji.pack.add({ "uji-labs/uji-plugins", "ericschmar/uji-tools" })

uji.provider.get("custom")
uji.provider.add({
    id = "custom",
    base_url = "https://livai-api.llnl.gov",
    api = uji.api.openai({ max_tokens_field = "max_completion_tokens" }),
    auth_env = { "LIVAI_API_KEY" },
    models = {
        { id = "claude-sonnet-5.5", context = 250000, output = 64000, reasoning = true },
        { id = "claude-opus-5.5",   context = 250000, output = 64000, reasoning = true },
        { id = "claude-haiku-5.5",   context = 250000, output = 64000, reasoning = true },
        { id = "gpt-6.1-sol", context = 250000, output = 64000, reasoning = true },
        { id = "gpt-6-luna", context = 250000, output = 64000, reasoning = true },
    }
})
uji.model.use({ provider = "custom", model = "claude-haiku-5.5", effort = "medium" })

-- Skills are folders of instructions the model reads when a task calls for
-- them. The last folder has uji-config, which explains this file and every
-- uji API, so you can ask uji to change its own setup.
require("skills").setup({
    roots = { "~/.agents/skills", ".uji/skills", ".agents/skills", "~/.config/uji/.agents/skills", "~/development/uji-tools/uji-ui-smell/skills" },
})

local tools = require("uji_tools").setup()
require("goal").setup({
  max_auto_turns = 10,
  toolbar = true,
})
require("spec_graph").setup({})
uji.context.add("spec-reminder", function()
  return { text = "Before you say you are done, update any spec this change affected and run spec_validate.", at = "turn" }
end)
uji.context.add("trail-reminder", function()
  return "The Trail MCP server is installed. Its tools are named trail__<tool>; use them when they fit the task."
end)
local subagents = require("managed_subagent")
subagents.setup({ concurrency = 2 })
uji.ui.configure({ theme = subagents.wrap_theme(require("uji.themes.gruvbox_dark")) })

require("themes").setup({})
require("websearch").setup({ backend = "exa" })
require("mcp").setup({
  servers = {
    trail = { cmd = { "bunx", "@trailhq/trail-code", "mcp" } },
  },
})
require("telescope").setup({ editor = "open -a Zed" })
require("memory").setup()
require("planmode").setup({})

uji.tool.policy({
    default = "allow",
    run_command = {
        default = "allow",
        deny = {
            "/\\brm\\s+(-[a-z]*r[a-z]*f[a-z]*|-[a-z]*f[a-z]*r[a-z]*)(\\s|$)/",
            "/\\bgit\\s+reset\\s+[^;&|\\n]*--hard(\\s|$)/",
            "/\\bgit\\s+clean\\s+[^;&|\\n]*-[a-z]*f[a-z]*(\\s|$)/",
        },
        allow = {
            "/^\\s*(ls|rg)(\\s|$)/",
            "find", "git status", "git diff",
            "/^(find|git status|git diff) [a-zA-Z0-9_./~ =,:@%+*-]+$/",
            "npm test", "pnpm test", "yarn test", "bun test",
            "bunx tsc", "node --test",
            "cargo test", "go test", "pytest", "python -m pytest", "python3 -m pytest",
            "/^(npm test|pnpm test|yarn test|bun test|cargo test|go test|pytest|python -m pytest|python3 -m pytest) [a-zA-Z0-9_./~ =,:@%+*-]+$/",
        },
    },
})


local ito = require("ito")
local statusline = require("statusline")
local api_usage = ito.state(nil)

local function refresh_api_usage()
    local key = uji.os.env("LIVAI_API_KEY")
    if key and key ~= "" then
        uji.http.request({
            url = "https://livai-tools.llnl.gov/api/v1/budget",
            headers = { authorization = "Bearer " .. key },
            timeout = 10,
        }, function(response)
            if response and response.status == 200 then
                local ok, budget = pcall(uji.json.decode, response.body)
                if ok and type(budget) == "table"
                    and type(budget.percent_used) == "number"
                    and type(budget.remaining) == "number" then
                    api_usage.value = string.format("API %.1f%% used · $%.2f left", budget.percent_used, budget.remaining)
                end
            end
        end)
    end
    uji.defer(300, refresh_api_usage)
end

local ApiUsage = ito.view(function()
    if api_usage.value then
        return ito.Text(api_usage.value):foreground(ito.theme().colors.syntax.constant)
    end
end)

uji.schedule(refresh_api_usage)

local ContextUsage = ito.view(function()
    local ctx = uji.session.context()
    local limit = ctx.usable or ctx.window
    local colors = ito.theme().colors
    if limit and limit > 0 then
        local pct = math.floor(ctx.used / limit * 100 + 0.5)
        local text = string.format("context %d%% (%.1fk/%dk)", pct, ctx.used / 1000, math.floor(limit / 1000 + 0.5))
        return ito.Text(text):foreground(pct >= 80 and colors.notice or colors.syntax.string)
    end
    if ctx.used and ctx.used > 0 then
        return ito.Text(string.format("context %.1fk tok", ctx.used / 1000)):foreground(colors.syntax.string)
    end
end)

uji.ui.toolbar({
    ito.ToolbarItem(ito.ToolbarPlacement.bottom_bar, function()
        return statusline.Bar({
            statusline.Cwd(), statusline.Model(),
            ito.Spacer(),
            ContextUsage(), statusline.Tokens(), statusline.Cache(), statusline.Turns(),
            ApiUsage(),
        })
    end),
})

uji.command.add("clear", {
    desc = "start a fresh session with an empty context",
    handler = function()
        if uji.session.state() == "working" then
            uji.notify("/clear: wait for the turn to finish or interrupt it first")
            return
        end
        local screen = ito.open()
        screen:suspend()
        local proc, err = uji.proc.spawn({ "uji", "new" }, {
            cwd = uji.session.info().directory,
            stdio = "inherit",
        })
        if not proc then
            screen:resume()
            uji.notify("/clear: " .. tostring(err))
            return
        end
        proc:wait()
        screen:resume()
        uji.quit()
    end,
})
