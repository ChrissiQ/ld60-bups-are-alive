# Goal 2 selects sense with short-lived plankton clouds

Sense costs upkeep (`Bup.SENSE_UPKEEP`), so a goal about it needs nutrient that a sensing bup reaches first: patches that appear at random and fade, which a bup steering up the slope reaches while they are rich and a drifting one reaches late. Real chemotactic bacteria gain this way: in the short-lived patches that lysing algae and sinking particles leave in the sea, they take up to several times the nutrient non-motile cells get (@Stocker2008). So goal 2 (Keen Senses) feeds the dish with a plankton bloom in open water: plankton burst at random places and times into clouds that spread and fade. Keeping those clouds steep on a big dish is what [0002](0002-clouds-stay-off-the-grid-until-it-resolves-them.md) is for.

## Considered options

- **Soft agar (a swim plate)**: selecting E. coli for faster spreading through soft agar evolves run speed and growth rate (@Fraebel2017), so a goal there would reward speed and growth and tell a misleading story about sense.
- **A gut**: the mouse gut selects E. coli that cannot swim and that grow faster on its sugars (@Leatham2005).
- **Picking the front-runners again and again** (the player moves the bups that arrive first to a fresh dish): the player does the selecting, and it selects speed along with sense.
- **A flow or a moving plume**: a cost every step, against top speed at x10,000.

## Consequences

- Whether the goal can be reached depends on how long a cloud stays steep enough to climb: the medium's thickness, husks and `Dish.PLANKTON_UNITS` all change it.
