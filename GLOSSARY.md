# Bups Are Alive

A realistic life simulator of bacteria evolving in petri dishes. This glossary holds the terms the player meets and the terms the design uses.

## Organisms and populations

**Bup**:
A single bacterium in a dish. Its size word and number make its name.
_Avoid_: Cell, organism, individual

**Bup number and name**:
Every bup has a number, given in birth order in the whole world and kept for its whole life. A bup's name is its size word and that number ("lil bup #578") unless the player renames it; a renamed bup keeps its number.

**Divisions**:
The number of divisions on one bup's line since its founding ancestor. A property of a bup.
_Avoid_: Generation

**Dish**:
One petri dish and the bups, nutrients, plankton and husks in it. A dish is a population.
_Avoid_: Population, colony, world

**Grid square**:
One square of a dish's nutrient grid, the field the nutrient is followed on. Not a bup.
_Avoid_: Cell

**Generation**:
A dish's count of its deepest lineage's divisions since the dish began. A property of a dish, starting at 0 in a new dish, and only rising. A bup's divisions before it entered the dish do not count.
_Avoid_: Divisions, population doublings

**Lineage**:
One bup's line of descent: its ancestors and descendants.
_Avoid_: Family tree, bloodline

**Family tree**:
The record of every bup in every dish, living and dead, and who descends from whom.
_Avoid_: Lineage, pedigree

**Genome**:
A bup's heritable traits: the genes speed, sense, metabolism and size, the states donor, mutator and key, and the harm it carries. Inherited clonally at division, with mutation — no shuffling between parents. Sense and size are genes like the rest.

**Metabolism**:
The gene that stands for a bup's whole balance between taking food in fast and getting less out of each bit. The word means that gene and nothing else: no other process in this project is called metabolism.

**Speed**:
The gene for how fast a bup swims. Not the playback speed, which multiplies simulated time.
_Avoid_: Playback speed, simulation speed

**Mutator**:
The gene for how many times the usual rate a bup's daughters get mutations: 1 is the usual rate, and the raised alleles are about 10, 100 and 150 times. "A mutator" is a bup or line carrying a raised allele; it has no advantage of its own and pays for its rate in harm.

**Donor**:
A bup carrying the F factor, which passes genes to a bup without it that it touches in conjugation. Every donor in the game is of the Hfr kind, and a receiver gets genes, never the F factor: only a mutation at birth makes or unmakes a donor.

**Key**:
The acetate key: a rare change in two steps that lets a line take acetate up about 2.2 times faster, nearly as fast as glucose. "Key" alone in design text means this and nothing else.

**Harm**:
The damage a line has built up from harmful mutations, as the share of food yield it costs. It goes down only by a rare repairing mutation. The word means the built-up damage, not the individual harmful mutations.

**Ceilings**:
A raised ceiling is a rare mutation that lifts the top of a gene's range for one line, up to three times, each raise costing growth. Cap and limit mean the bup limit; ceiling means a gene's range, and the two never mix.

**Reserve**:
The food-energy a bup holds in store, against the most its body can carry, and spends on upkeep and growth. Mass is the body; reserve is what runs it.
_Avoid_: Energy (only as the encyclopedia's gloss "Reserve (energy)"; say reserve)

**Upkeep**:
The energy a bup spends to stay alive, swim and sense, paid from its reserve all the time; a bigger or faster bup pays more. As a game setting it scales the cost of staying alive, not of swimming or sensing: no player chooses it, and the goals raise it.

## Time

**World**:
All running dishes together, sharing one simulation clock.
_Avoid_: Game, save, session

**Step**:
One fixed-length update of the simulation.
_Avoid_: Tick, frame

**Iteration**:
A batch of steps run together before the next picture of the dishes is shown.
_Avoid_: Tick, batch

**Sim time**:
Time as the simulation's clock counts it: real time multiplied by the playback speed. A dish's "day" is a simulated day.
_Avoid_: Real time, wall-clock time

## Games and settings

**Game**:
One play in goal or free mode, from its first dish to leaving it. Not the world, which outlives games.
_Avoid_: World, save, session

**Game setting**:
A setting the game holds once, shared by all its dishes: nutrient detail, medium, both husks, starvation, upkeep. A dish reads it from the game, not from a copy of its own.
_Avoid_: Dish setting

**Dish setting**:
A setting each dish holds for itself: size, bup limit, feed and bloom. Chosen per dish, when the dish is made.
_Avoid_: Game setting

**Goal mode**:
The mode that plays the experiments (goals) in order. Finishing goals unlocks the tools and settings later goals use, and the dish starts from the game's defaults.

**Free mode**:
The mode where the player chooses each dish's starting conditions. Its defaults are goal mode's settings, so an untouched free dish starts as a goal game's dish does.

**Pipette**:
A tool that moves the bups within a circle out of one dish into a new dish like it. Bups keep their numbers and family records through a pipette.

**Frozen dish**:
A dish stowed in the freezer: it leaves the running world and the world's clock exactly as it is, and comes back under its old number when thawed. The time it was frozen is not simulated.
_Avoid_: Saved dish (the game's save is another thing), paused dish

**Bup limit**:
The most bups a dish holds at once. Past it, the room for growth is made by removing bups near where the bups are growing, not from the whole dish, and a bup removed gives back no nutrient. Some interface text calls the same setting the population cap.

**Nutrient detail**:
How finely a dish tracks its nutrient: how many grid squares span the dish. Finer detail shows smaller clouds of nutrient but runs slower.
_Avoid_: Resolution, grid size

## Nutrient and what the dish holds

**Nutrient**:
The dissolved glucose and acetate in a dish's medium, clouds included, which bups take in. The general term.
_Avoid_: Food (only in player text; see Food)

**Food**:
Nutrient as the player reads it: what a bup eats. Player text may say food or nutrient; design text, code and decision records say nutrient.

**Food-limited**:
A bup whose energy reserve sits at its floor while it still grows, so all it takes in goes into growth. The reserve gauge's word, and the state's name in design text too.
_Avoid_: Starving (a starving bup no longer grows)

**Glucose**:
The main nutrient a bup takes in.
_Avoid_: Sugar

**Acetate**:
The second nutrient, which a bup releases when it takes in more glucose than its growth can use, and which other bups can take up.
_Avoid_: Second food

**Plankton**:
A floating cell that later bursts into a cloud of nutrient, or leaves a husk.
_Avoid_: Food patch, bloom

**Bloom**:
Plankton appearing in a dish by themselves, at random places, at a set rate per mm² per day.
_Avoid_: Plankton (one plankton is not a bloom)

**Cloud**:
A puff of nutrient released by a plankton bursting or by a bup dying.
_Avoid_: Plankton, puff

**Husk**:
The remnant a death leaves in place of a cloud when husks are on.
_Avoid_: Corpse, cloud

**Feed**:
Nutrient added to a dish steadily, at a set rate per mm² per hour — a dish setting. A dose is nutrient added once, at one place, by the player; a source keeps feeding, unlike a dose.

**Medium**:
The fluid that fills a dish: bups swim in it and nutrient spreads through it. A free-mode dish can have a medium thicker than water, in which food spreads slower and clouds last longer.

## Simulation data

**Word**:
Four bytes, one 32-bit value: the unit the simulation's GPU data is laid out and counted in. Not a word of a bup's name.
_Avoid_: Dword
