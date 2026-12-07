# Decision records

An ADR (architecture decision record) holds one decision the project has made and the reasons for it, the reasons a reader of the code cannot find there. This file is the format for every ADR here, whoever or whatever writes it; it replaces any tool's or skill's default format.

## When a decision gets one

All three hold:

1. **Hard to reverse**: changing it later costs real work.
2. **Surprising without context**: a reader of the code would wonder why it is this way, or "fix" it.
3. **A real trade-off**: there were genuine alternatives, and one won for stated reasons.

Here that is typically a mechanism chosen for realism over a simpler one, a cost accepted or refused for speed at x10,000, a place where realism is scaled for play, a boundary (what runs on the GPU and what on the host), or an alternative that keeps being suggested.

A decision is the maintainer's. An agent offers an ADR once a decision is made and records only made decisions; a proposal stays a proposal (an issue, a discussion).

Some things have a home already and get no ADR: a rule with its reason in `AGENTS.md` or a doc, a constant's value (its code comment), a fact from published work (`docs/sources.md`, cited where it is used).

## The file

- `docs/adr/NNNN-slug.md`: the next number after the highest here, four digits (`0001`, `0002`); the slug is the title in lowercase words joined by hyphens. A number is never reused.
- Start from a copy of [template.md](template.md) and delete its comments.

## Writing it

- **Title: the decision, as a present-tense statement.** "Plankton arrive in a bloom instead of growing", not "Plankton growth" or "Decision on plankton". The title alone tells a reader the rule.
- **Body: one paragraph.** The force that made a choice necessary, the decision, and the reasons that won it. Most ADRs are only the title and this paragraph.
- **Optional sections**, each only when it earns its place: **Considered options** when a rejected path is likely to be suggested again (each option with why it lost); **Consequences** when an effect follows that a reader would not guess.
- **Timeless.** Present tense, for any reader: no names, dates, sessions, plans, or the story of how the decision was reached. Git holds who and when.
- **One source per value and rule.** Name a constant or setting (`Dish.MAX_PLANKTON`) and leave its number in the code, unless the number is the decision. A rule kept elsewhere (`AGENTS.md`, a doc, a test) is linked, not restated; its home may link back here. When an ADR takes over a reason a code comment held, the comment shrinks to a pointer to the ADR.
- **The project's evidence rules.** A figure says what it was measured on, generically ("Windows, Direct3D 12"). A fact from published work is cited by key (`@Key`) with its entry in `docs/sources.md`. Terms are `GLOSSARY.md`'s.

## When the decision changes

An ADR always states what is decided now. A change to the decision rewrites its ADR in the same change as the code; the replaced choice moves under Considered options when it is worth remembering. A retitled ADR keeps its number, and links to it are updated. A decision that no longer applies is deleted along with its file.

## Example

The shape of a good one (an illustration of the format, not a record kept true):

```md
# The nutrient grid has the same number of squares at any dish size

The diffusion solve costs time in proportion to the grid's squares, once a step, and top playback speed depends on it. So the squares across a dish come from its nutrient resolution, not its size, and a big dish has coarse squares. A plankton's burst stays a cloud until it is wide enough for the grid (`Dish.CLOUD_HANDOVER`), so coarse squares do not blur a fresh burst.

## Considered options

- **Squares of one size on every dish**: the largest dish would need far more squares than the solve affords at x10,000.
```
