# The game holds its settings once and each dish simulates its own copy

Some settings are the game's, not a dish's: the nutrient detail, the medium, the two husk switches, starvation and the upkeep ([GLOSSARY.md](../../GLOSSARY.md)). On the screen there is one of each per game, so `Main.game_settings` holds them once and every `DishView` holds a reference to that object (`DishView.game_settings`); a dish's save holds none of them (`DishCodec`), the save holds them once (`SaveGame`), and a change of the upkeep is made once and sent to every running dish. In the simulation they stay per dish: `DishSpec`, the core's spec and the dish's row of device parameters carry every setting for each dish, and a dish is built from the game's values when it is struck, loaded, thawed or pipetted. The kernels read a setting from the dish's own row, and the motion table's pseudo-dishes and `tests/sim/medium_isolation_test.gd` each give a dish a medium of its own, so a game setting held once in the simulation would change every kernel and layout for no gain in speed or memory.

## Considered options

- **The game's settings in the pooled world**: the screen and the simulation would then agree in shape, but every kernel that reads a setting per dish would read it per world, the layouts would change, and a dish with a medium of its own (the tests and the tools that build one) could no longer be made.
- **Every dish holds and saves its own copy**: nothing ties the copies together, so a change of the upkeep has to reach every copy, a thawed dish can come back with settings the game no longer has, and a save repeats the settings in each dish.

## Consequences

- A dish struck with no game set (a test, the title screen, the setup screen's preview) makes a copy of its start as its game, and a dish loaded with none takes the blob's.
- The nutrient detail is held to the memory mode once, when the game begins (`MemoryMode.within_limits`), so the value saved and shown is the one that runs. A saved game's resolution is refused when out of range, because its saved grids are built for it.
- A dish's world takes its size, medium, husks and bloom from the dish's spec by one function (`DishWorld.configure`), a new dish's and a thawed one's alike, so the saved world holds none of them.
