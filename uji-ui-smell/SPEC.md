---
id: module-ui-smell
type: module-design
status: active
title: UI smell uji pack
depends-on: [uji-tools-pack]
tags: [uji, skill, ui]
---

## Responsibility

Give the agent a reviewable standard for user-facing UI: a skill that names the
recurring AI-generated UI smells, says how to audit a screen against them, and
asks that every visual flourish and line of copy be motivated by the user's task.

## Boundary

The pack is a skill root only. It has no Lua module, registers no tools or
commands, and is not part of the `uji_tools` `setup()` collection; it is loaded by
adding `uji-ui-smell/skills` to the skills plugin's roots. It does not change the
behavior of other skills or of any UI it audits.

## Invariants

- The skill is advisory. It guides review and edits to code the user asked about;
  it does not impose a design system on unrelated screens.
- The skill states its ideas in its own words. Attribution lives in `UPSTREAM.md`.
