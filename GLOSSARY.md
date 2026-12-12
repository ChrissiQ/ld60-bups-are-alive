# Bups Are Alive

A realistic life simulator of bacteria evolving in petri dishes. This glossary holds the terms the player meets and the terms the design uses.

## Organisms and populations

**Bup**:
A single bacterium in a dish. Its size word and number make its name.
_Avoid_: Cell, organism, individual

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

## Games and settings

**Game**:
One play in goal or free mode, from its first dish to leaving it. Not the world, which outlives games.
_Avoid_: World, save, session

**Game setting**:
A setting the game holds once, shared by all its dishes: nutrient detail, medium, both husks, starvation, upkeep. A dish reads it from the game, not from a copy of its own.
_Avoid_: Dish setting

**Dish setting**:
A setting each dish holds for itself: size, bup limit, feed and bloom. Chosen per dish, when it is struck.
_Avoid_: Game setting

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

## Simulation data

**Word**:
Four bytes, one 32-bit value: the unit the simulation's GPU data is laid out and counted in. Not a word of a bup's name.
_Avoid_: Dword
