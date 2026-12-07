import { statSync } from "node:fs";
import { resolve } from "node:path";
import { Server } from "@modelcontextprotocol/sdk/server/index.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { CallToolRequestSchema, ListToolsRequestSchema, type Tool } from "@modelcontextprotocol/sdk/types.js";
import { Value } from "typebox/value";
import type { ToolDefinition } from "./runtime.ts";
import { registerSpecTools } from "./tools/index.ts";
import { errorResult } from "./tools/shared.ts";
import { version } from "./package.json";

export function createSpecServer(root: string) {
  const cwd = resolve(root);
  if (!statSync(cwd).isDirectory()) throw new Error(`Spec root is not a directory: ${cwd}`);
  const tools = new Map<string, ToolDefinition>();
  registerSpecTools({
    registerTool(tool: ToolDefinition) {
      tools.set(tool.name, tool);
    },
  });
  const server = new Server({ name: "spec-graph", version }, {
    capabilities: { tools: {} },
    instructions: "Specs are the project's ground truth. Consult applicable specs before changing documented contracts or boundaries, and update the owning spec when those decisions change. Use the spec-graph skill for the workflow. Spec paths are relative to the server's project root. Use the host's file tools to read and edit prose; spec_update edits frontmatter only.",
  });
  server.setRequestHandler(ListToolsRequestSchema, () => ({
    tools: [...tools.values()].map(({ name, label, description, parameters }): Tool => ({
      name,
      title: label,
      description,
      inputSchema: { ...parameters, type: "object" },
      annotations: {
        readOnlyHint: !["spec_create", "spec_update", "spec_delete"].includes(name),
        destructiveHint: name === "spec_update" || name === "spec_delete",
        idempotentHint: !["spec_create", "spec_update", "spec_delete"].includes(name),
        openWorldHint: false,
      },
    })),
  }));
  server.setRequestHandler(CallToolRequestSchema, async (request, extra) => {
    const tool = tools.get(request.params.name);
    const params = request.params.arguments ?? {};
    try {
      if (!tool) throw new Error(`Unknown spec tool: ${request.params.name}`);
      if (!Value.Check(tool.parameters, params)) throw new Error(`Invalid parameters for ${tool.name}`);
      const result = await tool.execute(String(extra.requestId), params, extra.signal, undefined, { cwd });
      return { content: result.content, isError: result.isError ?? false };
    } catch (error) {
      const result = await errorResult(error instanceof Error ? error.message : String(error));
      return { content: result.content, isError: true };
    }
  });
  return server;
}

if (import.meta.main) {
  const args = process.argv.slice(2);
  if (args.length !== 0 && (args.length !== 2 || args[0] !== "--root")) {
    console.error("Usage: bun mcp.ts [--root PROJECT_DIRECTORY]");
    process.exit(1);
  }
  const root = args[1] ?? process.env.BEND_WORKDIR;
  if (!root && process.env.PLUGIN_ROOT) {
    console.error("Spec project root unavailable: set BEND_WORKDIR or pass --root PROJECT_DIRECTORY.");
    process.exit(1);
  }
  const server = createSpecServer(root ?? process.cwd());
  await server.connect(new StdioServerTransport());
}
