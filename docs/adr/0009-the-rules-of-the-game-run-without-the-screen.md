# The rules of the game run without the screen

A game has rules: which dishes are running and which are frozen, when a bup may be pipetted or a dish deleted, when play is paused, when the game ends, what is saved. In Godot the easy place for them is the script of the screen that shows the game, but a rule there can only be tested by loading the whole screen and reaching into its private variables. So the rules and the state they work on are plain objects in `scripts/game/` (`Game`, `Dish`, `PlayHolds`), and the screen is separate: its scripts are Godot nodes, the objects that draw, take the mouse and sit in a scene. The screen knows the game, and the game does not know the screen. `Main`, the game screen's script, holds a `Game`, calls it when the player does something, and listens to its signals to know what to show. For each `Dish` a `DishView` draws it and keeps what belongs to the screen, such as what is selected and which layers are shown. A test makes a `Game` or a `Dish` with a stand-in for the simulation (`FakeWorld`), calls it and reads the result, with no scene. To keep it so, a script in `scripts/game/` extends `RefCounted` and mentions no node class and no autoload (a node Godot loads at the start and any script can reach): one mention could make a test need the screen again. `tests/layer_lint_test.gd` fails on one.

## Considered options

- **The rules in the screen's script**, `Main`: no signals or calls between two objects, but every test of a rule needs the screen.
- **A layer of its own for the rules, below the screen**, as the model and the simulation are layers ([AGENTS.md](../../AGENTS.md#conventions-the-tests-enforce)): a layer may use only its own classes and those below it. The rules also make the messages the player reads, with `Strings`, and `Strings` uses classes of the interface (`KeyBindings`, `Control`, `Window`), so those would have to move down too. The rule about nodes gives what is needed, tests without a scene, and moves nothing.
- **`Dish` as the name of the node that draws**, with another name for the state: in `GLOSSARY.md` a dish is the state, and most code that speaks of a dish means that.

## Consequences

- A node leaves the simulation when it leaves the scene, but a plain object has no such moment. Whoever lets go of a `Dish` calls `Dish.leave_world` first, or the simulation goes on running it. `DishView._exit_tree` does so for the dish it draws.
- A function connected to a dish's own signal must not hold that dish: the two would then keep each other in memory for good. The signals of `Dish` that need it pass the dish along instead.
- Positions in `scripts/game/` are measured from the dish's centre, because where the dish lies on the screen is the screen's business. `DishView.to_dish` converts.
