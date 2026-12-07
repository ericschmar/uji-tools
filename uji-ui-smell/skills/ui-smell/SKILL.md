---
name: ui-smell
description: "Use when designing, reviewing, or changing user-facing UI, copy, or styling, or when asked to audit a screen for AI-generated UI slop (decorative flourish, filler copy, status badges, emoji, marketing voice, nested cards)."
---

# UI smell

## Principle

Every visual element, animation, and sentence in a user-facing interface must
help the user orient, understand state, or take the next action. If a choice
exists only to show that it was made, remove it. Adapted from "LLM UI Smells &
How to Avoid Them" by birep (see `UPSTREAM.md`).

## Smells to check

1. **Eyebrows and tactical furniture.** Tiny uppercase, tracked, monospace labels
   above headers (`01 — OVERVIEW // ACTIVE`, `// SYSTEM STATUS`). Remove them when
   the header already says what the section is. Monospace numbering belongs only
   in real terminal output or serial numbers.
2. **Context leakage.** Copy that describes the build, the stack, the prompt, or
   the server state rather than the user's task (`Built with React`, `Processed
   client-side`, `Your upload is in the queue`, raw database field names as
   labels). Write about what the user does.
3. **Pulsing badges and fake telemetry.** `ACTIVE`, `LIVE`, `SYNCED`, `VERIFIED`,
   or pulsing dots on static, normal states. Show badges only for exceptional or
   in-flight states (`DISCONNECTED`, `ERROR`, `SYNCING (3 left)`). Animate only
   real background work.
4. **Default purple and aurora.** Unprompted indigo or violet primaries, diagonal
   gradients, and blurred gradient blobs. Use a restrained neutral palette with
   one deliberate accent taken from the project's brand or existing theme. Prefer
   a flat solid color over a gradient.
5. **Fingernail cards and card inception.** Notch or pill tabs on card edges,
   cards nested in cards, and identical bordered cards on a rigid grid. Separate
   content with spacing, divider rules, and type scale. Make the primary workspace
   large and make secondary details compact.
6. **Emoji and decorative icons.** Emoji prefixes on headings, buttons, links, or
   bullets (`🚀 Fast`, `✨ Smart`, `💡 Tip`). Remove them from controls and
   headings. Where an icon helps, use one consistent single-weight icon set.
7. **Performative copy.** Verbs such as *elevate, supercharge, unleash,
   streamline, empower, seamless, intuitive*; taglines that promise an experience;
   hints that repeat the label beside a button; disabled buttons that explain
   themselves. Write literal, humble labels: `Open Tasks`, `Assign bugs, track
   progress, and ship updates.`, `Add a known value`.
8. **Second-order "tasteful AI".** Oatmeal or cream backgrounds, editorial serifs
   paired with mono, terracotta or sage accents, and decorative `//` on headings.
   These are the same statistical average in a different costume. Match the design
   to the medium and domain: an inventory tracker is not an apothecary catalogue.

## Procedure

1. Identify the screen, component, or copy in scope. Read the files that render
   it and the strings it shows. Do not audit unrelated screens.
2. Walk the smells above and record each hit as `path:line - smell - what to do`.
   Quote the offending text or style. Do not report a smell you have not seen in
   the code.
3. Ask of every flourish: does it communicate a state change, guide attention to
   a high-priority action, or orient the user? If not, it is unmotivated. Cut it.
4. Make the change when the user asked for it. Keep the diff minimal and in the
   project's existing style and component system. Do not restyle untouched code.
5. Verify with the project's own build, tests, or screenshots where available.

## Final check

| Check | Pass | Red flag |
| --- | --- | --- |
| Motivation | Each animation, gradient, and border shows state or hierarchy | "It looked too plain" |
| Eyebrows | Mono labels only for terminal output or serials | `01 // OVERVIEW` above an H2 |
| Telemetry | Badges only for non-default or in-flight states | Pulsing dot on a static item |
| Leakage | Copy is about the user's task | Stack or prompt details in the UI |
| Voice | Plain verbs and nouns | *Elevate, Unleash, Seamless* |
| Containers | Space and type structure the layout | Rigid grid of identical bordered cards |
| Icons | Monochrome, meaningful | `✨ 🚀 🔥` on headings and buttons |

If an element does not help the user understand what the tool does, where they
are, or what to do next, remove it.
