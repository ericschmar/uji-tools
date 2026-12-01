# Spec graph for Claude Code

A stdio MCP server that gives Claude Code the same seven spec tools as the
[uji-spec-graph](../uji-spec-graph/README.md) pack: `spec_grep`, `spec_get`,
`spec_graph`, `spec_create`, `spec_update`, `spec_delete` and `spec_validate`.
It reuses the uji pack's `spec_graph.core` and `spec_graph.model`, so results
match between the two hosts.

## Requirements

Lua 5.4 or later, plus `find`, `grep`, `mkdir`, and `pwd`. There is nothing to
build.

## Install

Register the server with Claude Code. Use the absolute path to `server.lua`:

```sh
claude mcp add --scope user spec-graph -- lua /absolute/path/to/claude-spec-graph/server.lua
```

Check that it connects:

```sh
claude mcp list
```

The tools appear to Claude Code as `mcp__spec-graph__spec_*`. The read tools are
annotated as read-only. Mutations are not, so Claude Code asks before running
them unless your permissions allow them.

## Hooks

`hooks.lua` gives Claude Code the spec rule and enforces plan mode. Add these
entries to `~/.claude/settings.json`, next to any existing hooks. Use the absolute
path to `hooks.lua`:

```json
"SessionStart": [{ "hooks": [{ "type": "command", "command": "lua /absolute/path/to/claude-spec-graph/hooks.lua" }] }],
"UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "lua /absolute/path/to/claude-spec-graph/hooks.lua" }] }],
"PreToolUse": [{ "matcher": "mcp__spec-graph__spec_(create|update|delete)|Write|Edit|MultiEdit", "hooks": [{ "type": "command", "command": "lua /absolute/path/to/claude-spec-graph/hooks.lua" }] }]
```

- `SessionStart` and `UserPromptSubmit` add the spec rule to the model's context.
- `PreToolUse` denies `spec_create`, `spec_update` and `spec_delete` while Claude
  Code is in plan mode, using the `permission_mode` field from the hook input. It
  also reminds the model to use `spec_update` when a spec file is edited directly.

## Scope and performance

The spec root is the directory Claude Code was started in, so start Claude Code
from a project directory, not your home folder. Launching from home indexes every
Markdown file under it, including copies of this repository, which produces
duplicate-id reports and a slow scan. The server runs one `find` per scan, so a
project-sized tree returns in about a second.

## Plan mode

The three mutation tools are denied while Claude Code is in plan mode. The check
is in the hook, not the server, so the MCP server works without the hook.

## Development

```sh
python3 tests/check.py
```

The test starts the server over stdio, runs each tool against a temporary
project, and checks the plan-mode refusal. It makes no model call.

See [SPEC.md](SPEC.md) for the boundary and invariants.
