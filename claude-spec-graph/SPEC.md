---
id: module-claude-spec-graph
type: module-design
status: active
title: Spec-graph Claude Code server
parent: module-spec-graph
tags: [spec-graph, claude-code]
---

## Responsibility

Expose the spec-graph tools to Claude Code as a stdio MCP server. It is the
Claude host for the same seven `spec_*` tools that the uji pack provides, with
the same names, arguments, bounds and error markers.

## Boundary

The server is pure Lua with no build step. It depends on `uji-spec-graph`'s
`spec_graph.core` and `spec_graph.model`, and on `lua/json.lua` and
`lua/host.lua` in this directory. It does not depend on uji. `host.lua` is the
only file that touches the filesystem and shell, and it must provide the same
interface uji supplies: `list`, `read`, `write`, `regex`, `root` and `message`.
It may also provide `files(root, ignored)`, which returns every indexable
Markdown file under a root in one call. The server uses it so a scan starts a
single `find` process instead of one per directory, which matters when the
session root is a large tree such as a home directory.

The server owns the MCP transport. Plan mode and the rule text are handled by
`hooks.lua`, not the server.

## Invariants

- Every tool result matches the uji pack's text for the same call. Errors carry
  the `Error:` marker and set `isError`.
- `spec_create`, `spec_update` and `spec_delete` are the only mutations. They
  are annotated as not read-only. Plan mode is enforced by `hooks.lua`, which
  denies them from the `permission_mode` field Claude Code sends, not by the
  server.
- The project root is the server's working directory, which Claude Code sets to
  the session's project.

## Hooks

`hooks.lua` is the Claude Code hook for the pack. It is configured in
`~/.claude/settings.json` for `SessionStart`, `UserPromptSubmit` and
`PreToolUse`. It prints the rule text as context, denies spec mutations in plan
mode, and reminds the model to use `spec_update` when a spec file is edited by
hand. It reads the rule from `spec_graph.core`, so the uji and Claude hosts
share one copy.

## Out of scope

The graph viewer and the TypeScript alternative.
