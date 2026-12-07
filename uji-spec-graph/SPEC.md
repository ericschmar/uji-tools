---
id: module-spec-graph
type: module-design
status: active
title: Spec-graph uji pack
depends-on: []
tags: [spec-graph, uji-plugin]
references: [module-claude-spec-graph]
---

## Responsibility

Expose frontmatter-tagged Markdown specs as a navigable graph in uji. The pack
provides seven `spec_*` tools, a spec-graph skill, and an always-on context rule
that makes applicable specs authoritative without requiring unrelated reading.

## Boundary

The pack is pure Lua; it needs no Bun, Node or build step. `lua/spec_graph/yaml.lua`
reads the YAML subset frontmatter uses. `model.lua` owns the is-a-spec rule,
in-place frontmatter editing, the derived graph, validation, bounded graph slices
and content grep, and never touches the filesystem or a host. `core.lua` holds
the seven tool handlers, their schemas, the path rules and output bounds. It is
host-neutral: it reaches the filesystem, regex, root and error messages only
through the host it is configured with. `init.lua` is the uji host adapter; it
binds `uji.fs`, `uji.regex`, `uji.session` and `uji.message`, registers the tools
through `uji.tool.add`, the rule through `uji.context.add`, and the plan-mode
guard. The Claude Code host is documented in
[module-claude-spec-graph](claude-spec-graph/SPEC.md), which reuses `core.lua`.

The spec root is the session's working directory. Every call rescans the
filesystem, so external edits are always seen and no index is authoritative.

## MCP integration

The same directory is an Agent Plugins 1.0 plugin for bise. `mcp.ts` registers
`tools/` directly with an MCP stdio server, reusing their schemas and validating
arguments before execution. The root is fixed at startup: an explicit `--root`
argument, then bise's `BEND_WORKDIR`, then the server's working directory for
non-plugin clients. A plugin launch (`PLUGIN_ROOT` set) without either an explicit
root or `BEND_WORKDIR` fails closed, because bise launches in the plugin directory.
Only bounded text and the error flag cross MCP; internal `details` are not exposed.
Read-only and destructive annotations describe behavior but do not enforce host
permissions or uji's plan-mode guard. The adapter never retries a mutation.

The skill is shared between hosts. MCP server instructions communicate the
spec-authority rule, but bise's plugin API has no hook support and cannot install
uji's always-on context rule. The Lua integration remains unchanged.

## Invariants

- The filesystem is the source of truth. Specs are Markdown files whose YAML
  frontmatter carries nonempty `id` and `type` fields. Build and tooling
  directories (`node_modules`, `.git`, `dist`, `build`, assistant scratch
  directories) are not indexed and symlinks are never followed.
- Only create, update, and delete mutate project files. Update edits frontmatter
  in place, preserving prose, comments, unknown fields, ordering, and line
  endings; only the fields it changes are rewritten.
- Read tools default to allow; mutation tools default to ask. The user's uji
  policy still takes precedence, and plan mode denies mutations.
- Results are bounded to 50 KiB and 2,000 lines; overflow is saved to a
  temporary file with an explicit notice. Errors carry an `Error:` marker.

## Out of scope

A graph viewer, semantic search, spec moves/renames, full YAML (anchors, nested
maps and multi-document files are not frontmatter), and migrating existing plain
Markdown documents to the frontmatter schema.
