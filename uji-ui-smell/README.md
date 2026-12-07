# UI smell for uji

A uji skill pack that gives the agent a checklist for spotting AI-generated UI
slop: decorative eyebrows, leaked implementation copy, pulsing fake status,
default purple gradients, fingernail cards, emoji decoration, performative
marketing copy, and the "tasteful AI" cream-and-serif look.

It is a skill, not a set of tools. The guidance is judgment about a screen, so
it lives in `skills/ui-smell/SKILL.md` and the agent reads it when the task
matches. It adds no model tools, no slash commands, and no runtime dependencies.

## Install

Within the uji-tools collection, add this skill root to your existing
`require("skills").setup(...)` call alongside the spec-graph root:

```lua
tools.path("uji-ui-smell/skills")
```

Or, when using this directory directly:

```lua
{ dir = "~/develop/uji-tools/uji-ui-smell/skills" }
```

Do not call skills setup a second time. Run `/reload`, then use
`/skill:ui-smell` or ask for a UI review.

## Attribution

The smell catalogue and checklist are adapted from birep's
[LLM UI Smells & How to Avoid Them](https://gist.github.com/birep/bb865b2799d3f86d55fde62d7911afbb).
See [UPSTREAM.md](UPSTREAM.md).

## Checks

Run `python3 tests/check.py` from the repository root to confirm the skill is
bundled and loads from the collection.
