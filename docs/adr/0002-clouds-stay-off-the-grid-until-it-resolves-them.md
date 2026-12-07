# Clouds stay off the grid until it resolves them

A dish's nutrient grid has the same number of squares across at any size but the smallest (`DishGrid.squares_across`), because the diffusion solve costs time in proportion to its squares every step and top speed depends on it. A big dish's squares are then millimetres wide, while a plankton bursts into a cloud a few hundred µm across (`Dish.PLANKTON_PATCH_RADIUS`). Put straight on the grid, a cloud is spread over a square and its slope is too shallow for sense to pay: in a 90 mm dish of 100,000 bups over 300 h, squares of 1,800 µm left sense creeping up while speed fell, and squares of 450 µm, or the coarse squares with clouds, evolved sense with speed held [measured]. So a cloud is kept as a Gaussian of its own until it has spread to `Dish.CLOUD_HANDOVER` of a square, then handed to the grid with all its mass. Clouds cost time where there are clouds; a finer grid costs it on every square, every step.

## Considered options

- **A finer grid**: squares of 450 µm on the biggest dish (`StartConditions.MAX_DISH_RADIUS`) are over a hundred times the default grid's squares (`StartConditions.MIN_NUTRIENT_RESOLUTION`) [derived], paid every step at x10,000.

## Consequences

- Nutrient is held two ways, and everything that reads it takes both: a bup's uptake and steering, the probes and the nutrient picture ([Cloud lists](../simulation.md#cloud-lists)).
- `StartConditions.nutrient_resolution` stays an advanced option: a cloud is handed to a coarse grid while it is still steep enough to climb, most of all in water, and finer squares keep it truer.
