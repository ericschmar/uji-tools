#!/usr/bin/env python3
import json
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SERVER = ROOT / "server.lua"


class Session:
    def __init__(self, project, home):
        env = dict(os.environ, HOME=str(home))
        self.process = subprocess.Popen(
            ["lua", str(SERVER)], cwd=project, env=env,
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        )
        self.next_id = 1

    def call(self, method, params=None):
        request = {"jsonrpc": "2.0", "id": self.next_id, "method": method}
        if params is not None:
            request["params"] = params
        self.next_id += 1
        self.process.stdin.write(json.dumps(request) + "\n")
        self.process.stdin.flush()
        response = json.loads(self.process.stdout.readline())
        assert response["id"] == request["id"], response
        return response

    def tool(self, name, arguments):
        response = self.call("tools/call", {"name": name, "arguments": arguments})
        assert "error" not in response, response
        return response["result"]

    def close(self):
        self.process.stdin.close()
        assert self.process.wait(timeout=10) == 0, self.process.stderr.read()


def has(text, needle):
    assert needle in text, needle + " not in: " + text


with tempfile.TemporaryDirectory(prefix="claude-spec-graph-") as temporary:
    directory = Path(temporary)
    project = directory / "project"
    home = directory / "home"
    project.mkdir()
    home.mkdir()
    session = Session(project, home)

    init = session.call("initialize", {"protocolVersion": "2024-11-05"})["result"]
    assert init["serverInfo"]["name"] == "spec-graph", init
    assert "tools" in init["capabilities"], init

    tools = session.call("tools/list")["result"]["tools"]
    names = sorted(tool["name"] for tool in tools)
    assert names == sorted(["spec_grep", "spec_get", "spec_graph", "spec_create",
                            "spec_update", "spec_delete", "spec_validate"]), names
    read_only = {tool["name"] for tool in tools if tool["annotations"]["readOnlyHint"]}
    assert read_only == {"spec_grep", "spec_get", "spec_graph", "spec_validate"}, read_only

    def run(name, arguments):
        result = session.tool(name, arguments)
        return result["content"][0]["text"]

    has(run("spec_create", {"path": "SPEC.md", "id": "root", "type": "goal-and-requirements", "title": "Root: the goal", "tags": ["a", "b"]}), "Created")
    has((project / "SPEC.md").read_text(), 'title: "Root: the goal"')
    has(run("spec_create", {"path": "sub/child.md", "id": "child", "type": "module-design", "title": "Child", "parent": "root", "dependsOn": ["root"], "status": "active"}), "Created")
    has(run("spec_create", {"path": "node_modules/x.md", "id": "x", "type": "module-design", "title": "X"}), "ignored")
    has(run("spec_create", {"path": "../x.md", "id": "x", "type": "module-design", "title": "X"}), "inside the project")
    has(run("spec_create", {"path": "SPEC.md", "id": "y", "type": "module-design", "title": "X"}), "already exists")
    has(run("spec_get", {"id": "child"}), "depends-on -> root (SPEC.md)")
    has(run("spec_get", {"id": "root"}), "referenced by:")
    has(run("spec_get", {"id": "nope"}), "Error: No spec")

    with open(project / "SPEC.md", "a", encoding="utf-8") as file:
        file.write("\nNeedle 外部 🧪\n")
    has(run("spec_grep", {"pattern": "needle"}), "外部 🧪")
    has(run("spec_grep", {"pattern": "ne+dle", "regex": True}), "SPEC.md:")
    has(run("spec_grep", {"pattern": "(", "regex": True}), "Invalid search pattern")
    has(run("spec_grep", {"pattern": "Responsibility", "type": "module-design"}), "sub/child.md")
    has(run("spec_grep", {"pattern": "zzz"}), "No matches.")
    has(run("spec_graph", {"root": "root", "direction": "subtree"}), "child --parent--> root")
    has(run("spec_graph", {"root": "child", "direction": "ancestors"}), "root [goal")
    has(run("spec_graph", {"root": "child", "direction": "neighbors"}), "child --depends-on--> root")
    has(run("spec_validate", {}), "valid")

    child = (project / "sub" / "child.md").read_text()
    (project / "sub" / "child.md").write_text(child.replace("title: Child\n", "# keep me\ntitle: Child\nowner: eric # trailing\n"))
    has(run("spec_update", {"id": "child", "set": {"title": "Changed: yes"}, "addList": {"tags": ["t1"], "references": ["root"]}, "removeList": {"depends-on": ["root"]}}), "Updated")
    after = (project / "sub" / "child.md").read_text()
    has(after, "# keep me")
    has(after, "owner: eric # trailing")
    has(after, 'title: "Changed: yes"')
    has(after, "tags: [t1]")
    assert "depends-on" not in after, after
    has(run("spec_update", {"id": "child", "set": {"id": "z"}}), "Cannot rename")
    has(run("spec_update", {"id": "child", "remove": ["type"]}), "protected")

    (project / "a.md").write_text("---\nid: a\ntype: task-spec\ntitle: A\nparent: b\nreferences: [missing]\n---\nbody\n")
    (project / "b.md").write_text("---\nid: b\ntype: task-spec\ntitle: B\nparent: a\n---\n")
    (project / "dup.md").write_text("---\nid: child\ntype: task-spec\ntitle: D\n---\n")
    report = run("spec_validate", {})
    has(report, "Duplicate ids")
    has(report, "[missing]")
    has(report, "Parent cycles")

    big = "\n".join(f"bulk line {index}" for index in range(1, 3001))
    (project / "big.md").write_text("---\nid: big\ntype: task-spec\ntitle: B\n---\n" + big)
    has(run("spec_grep", {"pattern": "bulk"}), "More matches: repeat spec_grep")

    (project / "node_modules").mkdir(exist_ok=True)
    (project / "node_modules" / "pkg.md").write_text("---\nid: ignored-only\ntype: task-spec\ntitle: Ignored\n---\n")
    has(run("spec_get", {"id": "ignored-only"}), "No spec with id")

    unknown = session.call("tools/call", {"name": "spec_nope", "arguments": {}})
    assert "error" in unknown, unknown
    missing = session.call("nope/method")
    assert missing["error"]["code"] == -32601, missing

    session.close()

    def hook(event):
        result = subprocess.run(
            ["lua", str(ROOT / "hooks.lua")], cwd=project, input=json.dumps(event),
            capture_output=True, text=True, timeout=10,
        )
        assert result.returncode == 0, result.stderr
        return result.stdout

    has(hook({"hook_event_name": "SessionStart"}), "ground truth")
    has(hook({"hook_event_name": "UserPromptSubmit"}), "ground truth")

    plan = json.loads(hook({"hook_event_name": "PreToolUse", "tool_name": "mcp__spec-graph__spec_create", "permission_mode": "plan", "tool_input": {}}))
    assert plan["hookSpecificOutput"]["permissionDecision"] == "deny", plan
    has(plan["hookSpecificOutput"]["permissionDecisionReason"], "plan mode")
    assert hook({"hook_event_name": "PreToolUse", "tool_name": "mcp__spec-graph__spec_get", "permission_mode": "plan", "tool_input": {}}) == ""
    assert hook({"hook_event_name": "PreToolUse", "tool_name": "mcp__spec-graph__spec_create", "permission_mode": "default", "tool_input": {}}) == ""

    has(hook({"hook_event_name": "PreToolUse", "tool_name": "Edit", "permission_mode": "default", "tool_input": {"file_path": str(project / "SPEC.md")}}), "spec_update")
    (project / "notes.md").write_text("# Notes\nplain text, no frontmatter\n")
    assert hook({"hook_event_name": "PreToolUse", "tool_name": "Edit", "permission_mode": "default", "tool_input": {"file_path": str(project / "notes.md")}}) == ""

    print("passed real stdio MCP: handshake, seven tools, read-only hints, in-place edits, validation, bounds; hooks: rule context, plan-mode deny, spec-edit reminder")
