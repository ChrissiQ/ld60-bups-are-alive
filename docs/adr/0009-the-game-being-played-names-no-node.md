# The game being played names no node

The rules of a game (a dish's state and its link to the simulation, what may be frozen, pipetted or deleted, when play is held) have to be tested one at a time, and inside the scene that shows them each test needs the whole screen and reaches into its private state. The scripts in `scripts/game/` therefore hold that state and those rules as `RefCounted` classes that name no node class and no autoload: a test makes one on a `FakeWorld` and calls it, and the screen's nodes hold one and listen to its signals. `Dish` is a dish there; `DishView` is the node that draws one and keeps what is in pixels (the picks, the layers, the preview). `tests/layer_lint_test.gd` holds the folder to it.

## Considered options

- **The rules in `Main`**: nothing to pass between two objects, but every rule is reached through the scene's wiring.
- **A fourth layer between the simulation and the screen**: `MemoryMode` and the goals build text with `Strings`, which names `KeyBindings`, `Control` and `Window`, so a strict layer pulls the interface's text helpers down with it. What matters is that no scene is needed, and "names no node class" says that.
- **`Dish` for the node, and a "model" class for the state**: the glossary's Dish is the state, and most code that names a dish wants it.

## Consequences

- A `Dish` is freed when nothing holds it, which is no moment to count on: whoever drops one calls `Dish.leave_world` first, and `DishView._exit_tree` does it for a view's dish.
- A lambda or a bound call on a dish's own signal that captures the dish keeps it alive for good. `Dish`'s signals hand the dish over instead.
- Positions in `scripts/game/` are the dish's own, from its centre; the view converts (`DishView.to_dish`).
