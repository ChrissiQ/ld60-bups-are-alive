# Decision records

An ADR (architecture decision record) holds one decision the project has made and the reasons for it, the reasons a reader of the code cannot find there. This file's rules and format hold for every ADR here, whoever or whatever writes it, and replace any tool's or skill's (an ADR is written, not offered).

## When a decision gets one

All three hold:

1. **Hard to reverse**: changing it later costs real work.
2. **Surprising without context**: a reader of the code would wonder why it is this way, or "fix" it.
3. **A real trade-off**: there were genuine alternatives, and one won for stated reasons.

Here that is typically a mechanism chosen for realism over a simpler one, a cost accepted or refused for speed at x10,000, a place where realism is scaled for play, a boundary (what runs on the GPU and what on the host), or an alternative that keeps being suggested.

Check every change against these tests. One that meets them gets its ADR in the same change, written without asking: a change the maintainer asked for is a decision made. A choice not yet made (a proposal, options still open) gets none and stays an issue or a discussion.

Some things have a home already and get no ADR: a rule with its reason in `AGENTS.md` or a doc, a constant's value (its code comment), a fact from published work (`docs/sources.md`, cited where it is used).

## The file

- `docs/adr/NNNN-slug.md`: the next number after the highest here, four digits (`0001`, `0002`); the slug is the title in lowercase words joined by hyphens. A number is never reused.
- Start from a copy of [template.md](template.md) and delete its comments.

## Writing it

- **Title: the decision, as a present-tense statement.** "Plankton arrive in a bloom instead of growing", not "Plankton growth" or "Decision on plankton". The title alone tells a reader the rule.
- **Body: one paragraph.** The force that made a choice necessary, the decision, and the reasons that won it. Most ADRs are only the title and this paragraph.
- **Optional sections**, each only when it earns its place: **Considered options** when a rejected path is likely to be suggested again (each option with why it lost); **Consequences** when an effect follows that a reader would not guess.
- **Timeless.** Present tense, for any reader: no names, dates, sessions, plans, or the story of how the decision was reached. Git holds who and when.
- **Code in backticks, and nothing else.** A class (`Governor`), a member (`Plankton.MAX_FLOATING`; a script with no class name is named by its file, `main.gd` as `Main.freeze_dish`) or a path (`scripts/model/genome.gd`). `tests/adr_test.gd` fails on a name that no longer exists, so a rename updates the ADRs that name it.
- **One source per value and rule.** Name a constant or setting (`Plankton.MAX_FLOATING`) and leave its number in the code, unless the number is the decision. A rule kept elsewhere (`AGENTS.md`, a doc, a test) is linked, not restated; its home may link back here. When an ADR takes over a reason a code comment held, the comment shrinks to a pointer to the ADR.
- **The project's evidence rules.** A figure says what it was measured on, generically ("Windows, Direct3D 12"). A fact from published work is cited by key (`@Key`) with its entry in `docs/sources.md`. Terms are `GLOSSARY.md`'s.

## When the decision changes

An ADR always states what is decided now. A change to the decision rewrites its ADR in the same change as the code; the replaced choice moves under Considered options when it is worth remembering. A retitled ADR keeps its number, and links to it are updated. A decision that no longer applies is deleted along with its file.

## Example

[0002](0002-clouds-stay-off-the-grid-until-it-resolves-them.md) has the shape of a good one: a title that states the rule, one paragraph with the measured reason, a rejected option likely to be suggested again, and effects a reader would not guess.
