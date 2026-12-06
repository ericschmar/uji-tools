import { afterEach, expect, test } from "bun:test";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";
import { manifest } from "../bridge.ts";
import { createSpecServer } from "../mcp.ts";

const roots: string[] = [];
const clients: Client[] = [];
function temporaryRoot() {
  const root = mkdtempSync(join(tmpdir(), "spec-mcp-test-"));
  roots.push(root);
  return root;
}
async function connect(cwd: string, root?: string, env: Record<string, string> = {}) {
  const client = new Client({ name: "spec-test", version: "1.0.0" });
  clients.push(client);
  await client.connect(new StdioClientTransport({
    command: process.execPath,
    args: [fileURLToPath(new URL("../mcp.ts", import.meta.url)), ...(root ? ["--root", root] : [])],
    cwd,
    env: { PATH: process.env.PATH ?? "", ...env },
    stderr: "pipe",
  }));
  return client;
}
function text(result: Awaited<ReturnType<Client["callTool"]>>) {
  return (result.content as { type: string; text: string }[]).map((block) => block.text).join("\n");
}
afterEach(async () => {
  await Promise.all(clients.splice(0).map((client) => client.close()));
  for (const root of roots.splice(0)) rmSync(root, { recursive: true, force: true });
});

test("MCP lists the shared schemas with mutation annotations", async () => {
  const client = await connect(temporaryRoot());
  const { tools } = await client.listTools();
  expect(tools.map((tool) => tool.name)).toEqual(manifest.map((tool) => tool.name));
  for (const tool of tools) {
    expect(tool.inputSchema).toEqual({ ...manifest.find((entry) => entry.name === tool.name)!.parameters, type: "object" });
    expect(tool.annotations?.readOnlyHint).toBe(!["spec_create", "spec_update", "spec_delete"].includes(tool.name));
    expect(tool.annotations?.openWorldHint).toBe(false);
  }
  expect(tools.find((tool) => tool.name === "spec_delete")!.annotations?.destructiveHint).toBe(true);
});

test("MCP round-trips all seven tools and picks up external prose edits", async () => {
  const root = temporaryRoot();
  const client = await connect(root);
  const call = (name: string, args: Record<string, unknown> = {}) => client.callTool({ name, arguments: args });
  const created = await call("spec_create", { path: "docs/SPEC.md", id: "example", type: "module-design", title: "Example" });
  expect(created.isError).toBe(false);
  expect(text(created)).toContain("Created docs/SPEC.md");
  const path = join(root, "docs/SPEC.md");
  writeFileSync(path, readFileSync(path, "utf8") + "\nExternal prose 🧪\n");
  const found = await call("spec_get", { id: "example" });
  expect(text(found)).toContain("docs/SPEC.md");
  expect(found).not.toHaveProperty("details");
  expect(text(await call("spec_grep", { pattern: "External prose" }))).toContain("External prose 🧪");
  expect(text(await call("spec_graph", { root: "example", direction: "subtree" }))).toContain("example");
  const updated = await call("spec_update", { id: "example", set: { title: "Updated" } });
  expect(updated.isError).toBe(false);
  expect(readFileSync(path, "utf8")).toContain("External prose 🧪\n");
  expect(text(await call("spec_get", { id: "example" }))).toContain("Updated");
  expect((await call("spec_validate")).isError).toBe(false);
  expect((await call("spec_delete", { id: "example" })).isError).toBe(false);
  expect((await call("spec_get", { id: "example" })).isError).toBe(true);
});

test("MCP rejects invalid calls and unsafe paths without writing files", async () => {
  const root = temporaryRoot();
  const client = await connect(root);
  for (const [name, args] of [
    ["missing_tool", {}],
    ["spec_create", { path: "SPEC.md", id: "bad", type: "unknown", title: "Bad" }],
    ["spec_get", { id: 12 }],
    ["spec_create", { path: "../escape.md", id: "escape", type: "module-design", title: "Escape" }],
  ] as const) {
    const result = await client.callTool({ name, arguments: args });
    expect(result.isError).toBe(true);
    expect(text(result)).toContain("Error:");
  }
  expect(text(await client.callTool({ name: "spec_validate" }))).not.toContain("bad");
});

test("explicit MCP root overrides the launch directory", async () => {
  const cwd = temporaryRoot();
  const root = temporaryRoot();
  writeFileSync(join(root, "SPEC.md"), "---\nid: selected\ntype: module-design\n---\n");
  writeFileSync(join(cwd, "SPEC.md"), "---\nid: wrong\ntype: module-design\n---\n");
  const client = await connect(cwd, root, { BEND_WORKDIR: cwd, PLUGIN_ROOT: cwd });
  expect((await client.callTool({ name: "spec_get", arguments: { id: "selected" } })).isError).toBe(false);
  expect((await client.callTool({ name: "spec_get", arguments: { id: "wrong" } })).isError).toBe(true);
});

test("bise plugin launch indexes BEND_WORKDIR instead of its plugin cwd", async () => {
  const plugin = temporaryRoot();
  const workspace = temporaryRoot();
  writeFileSync(join(workspace, "SPEC.md"), "---\nid: project\ntype: module-design\n---\n");
  writeFileSync(join(plugin, "SPEC.md"), "---\nid: plugin\ntype: module-design\n---\n");
  const client = await connect(plugin, undefined, { BEND_WORKDIR: workspace, PLUGIN_ROOT: plugin });
  expect((await client.callTool({ name: "spec_get", arguments: { id: "project" } })).isError).toBe(false);
  expect((await client.callTool({ name: "spec_get", arguments: { id: "plugin" } })).isError).toBe(true);
});

test("plugin launch fails closed without an agent working directory", () => {
  const plugin = temporaryRoot();
  const result = Bun.spawnSync({
    cmd: [process.execPath, fileURLToPath(new URL("../mcp.ts", import.meta.url))],
    cwd: plugin,
    env: { PATH: process.env.PATH ?? "", PLUGIN_ROOT: plugin },
    stdin: "ignore",
  });
  expect(result.exitCode).toBe(1);
  expect(result.stderr.toString()).toContain("Spec project root unavailable");
  expect(result.stdout.toString()).toBe("");
});

test("MCP refuses an invalid root before serving", () => {
  const root = temporaryRoot();
  expect(() => createSpecServer(join(root, "missing"))).toThrow();
  writeFileSync(join(root, "file"), "not a directory");
  expect(() => createSpecServer(join(root, "file"))).toThrow("not a directory");
});
