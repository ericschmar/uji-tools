-- Filesystem, regex and root for the Claude stdio server, behind the same
-- interface uji supplies to spec_graph.core. Shell tools do the work: find for
-- listings, grep for regex.
local M = {}

local function quote(text)
    return "'" .. (text:gsub("'", "'\\''")) .. "'"
end

local function run(command)
    local pipe = io.popen(command .. " 2>/dev/null")
    if not pipe then return nil end
    local output = pipe:read("a")
    local _, _, code = pipe:close()
    return output, code
end

-- Lists directory entries as { name, type } with type "dir", "file" or "link".
-- Returns nil when the directory cannot be read.
function M.list(directory)
    local base = quote(directory)
    local all, code = run("find " .. base .. " -mindepth 1 -maxdepth 1")
    if not all or code ~= 0 then return nil end
    local links = run("find " .. base .. " -mindepth 1 -maxdepth 1 -type l") or ""
    local dirs = run("find " .. base .. " -mindepth 1 -maxdepth 1 -type d") or ""
    local kinds = {}
    for path in links:gmatch("[^\n]+") do kinds[path] = "link" end
    for path in dirs:gmatch("[^\n]+") do kinds[path] = "dir" end
    local entries = {}
    for path in all:gmatch("[^\n]+") do
        local name = path:match("([^/]+)$")
        entries[#entries + 1] = { name = name, type = kinds[path] or "file" }
    end
    return entries
end

-- Returns every indexable Markdown file under root in one find call, pruning
-- the ignored directories and never following symlinks. Paths are absolute.
function M.files(root, ignored)
    local prune = {}
    for name in pairs(ignored) do prune[#prune + 1] = "-name " .. quote(name) end
    local output = run("find " .. quote(root) .. " \\( -type d \\( " .. table.concat(prune, " -o ") .. " \\) -prune \\) -o -type f -name '*.md' -print")
    local files = {}
    for path in (output or ""):gmatch("[^\n]+") do files[#files + 1] = path end
    return files
end

function M.read(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local content = file:read("a")
    file:close()
    return content
end

-- Creates missing parent directories, as uji.fs.write does for spec_create.
function M.write(path, content)
    local directory = path:match("^(.*)/[^/]*$")
    if directory and directory ~= "" then run("mkdir -p " .. quote(directory)) end
    local file, err = io.open(path, "wb")
    if not file then return nil, err end
    local ok, write_err = file:write(content)
    file:close()
    if not ok then return nil, write_err end
    return true
end

-- Returns an object with test(line), or nil and a message. Uses extended
-- regular expressions from grep; a leading "(?i)" from the model means case
-- insensitive.
function M.regex(pattern)
    local flags, body = "", pattern
    if body:sub(1, 4) == "(?i)" then
        flags, body = "-i ", body:sub(5)
    end
    local _, probe = run("grep -E " .. flags .. "-e " .. quote(body) .. " </dev/null")
    if probe == 2 then return nil, "not a valid extended regular expression" end
    return {
        test = function(_, line)
            local _, status = run("printf '%s\\n' " .. quote(line) .. " | grep -E -q " .. flags .. "-e " .. quote(body))
            return status == 0
        end,
    }
end

function M.root()
    local output = run("pwd") or ""
    return (output:gsub("\n$", ""))
end

function M.message(err)
    return tostring(err)
end

return M
