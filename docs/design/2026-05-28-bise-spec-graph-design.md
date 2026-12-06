# Bise spec-graph plugin

## Design

The existing `uji-spec-graph` directory is both a uji pack and an Agent Plugins 1.0
plugin. Bise starts a Bun stdio MCP adapter using `mcp.json`; the adapter registers
the same host-neutral tool schemas and handlers as uji. No graph implementation
or tool schema is copied. The existing skill is shared and uses host-neutral file
tool terminology.

The server fixes its project root at startup: `--root` overrides bise's
`BEND_WORKDIR`; other MCP clients default to their working directory. Plugin
launches without a known project root fail closed because bise starts servers in
the plugin directory. It returns bounded text and MCP error flags,
without exposing internal presentation details. MCP annotations describe read and
mutation behavior, while permission enforcement belongs to the host.

Bise does not support plugin hooks. Server instructions and the discoverable skill
communicate the spec workflow but do not claim to install an always-on context
rule. Uji retains its existing Lua rule and approval behavior unchanged.

## Verification

An SDK client connects to the real stdio process to check discovery, schema
validation, all seven handlers, external edits, mutations, root isolation, and
error propagation. Existing core, tool, and uji integration tests remain in force.
