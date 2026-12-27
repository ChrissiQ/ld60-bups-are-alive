# A dish at its limit loses bups near where the bups grow

At its limit (`StartConditions.bup_limit`) a dish has to remove as many bups as its growth would add. Removing them at random from the whole dish, as a Moran process does, makes a line that grows more slowly than the dish's average die out everywhere at once, however far it is from a faster one: a region empties before any competitor gets there. The room for growth is therefore taken from near where the growth is: the dish's grid is cut into equal blocks (`DishGrid.neighbourhoods_across`, about `Biology.NEIGHBOURS` bups each at the limit), each block counts its bups and their growth in the step, and a bup's chance of being removed is the dish's share times how much faster than the dish's average the growth per bup is in its block. What is already over the limit (after the player lowered it) is still taken evenly. A slower line keeps its ground until a faster one reaches it, and a takeover advances from where the faster line is. This is a mechanism chosen for realism over the simpler rule: a bup is displaced by what grows beside it. It makes no claim about real colonies.

## Considered options

- **Weighting by local crowding**: in a full dish of even density it is the random rule again.
- **Blocking divisions at the limit**: it nearly stops evolution in a full dish.
- **Keeping last step's births a square**: it adds state to clear, grow and move, and is noisy at short steps.
- **Finding each birth's nearest neighbour**: a search for each birth, for a finer grain than a bup's own movement in a step.
- **Counting births, not growth**: births per block per step are 0 or 1 at the longest step and nearly always 0 at short ones, so the trim would spread evenly at low speed. Growth in mass is there in every step at every speed.

## Consequences

- A better line that starts in one place takes longer to take a dish over, and evenly mixed lines take as long as before. An empty region is filled from its edge.
- A block is never finer than a grid square, so a dish with a coarse grid has coarse blocks; a finer nutrient grid makes them finer, at no other cost.
- The count is a pair of words a block, added to by every bup in a dish that trims. Packed at the dish's first grid squares it costs about 2% of the speed with 100 small dishes and 1% with 2,000,000 bups in one (Windows, Direct3D 12); a pair for every grid square, read and cleared in each, cost 5%. The kernel that swims and demands binds one buffer more (`gpu/src/field/pool_swim_demand.glsl`).
