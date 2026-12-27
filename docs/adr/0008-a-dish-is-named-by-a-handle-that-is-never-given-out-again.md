# A dish is named by a handle that is never given out again

The game and the simulation run on two threads, so a snapshot, a picture, a refusal or a reply can still speak of a dish the game has already trashed, frozen or left behind with its screen. A dish's world number cannot tell such an answer from one about a dish that is running: the numbers start again with each game, and the menu's backdrop and a new game's first dish have the same one. `WorldClient` therefore names each dish by a handle from a counter that only grows (`WorldClient._last_handle`), and everything that crosses between the two sides has it. What a snapshot has under a handle is that dish's, so a reader only asks whether the snapshot has the handle. The counter is static because one run of the program can make several clients (`SimService.use_backend`, the tests), and an answer of one must not name a dish of the next.

## Considered options

- **The lowest free number, with a count that says which dish holds it now**: every state, picture and refusal must carry the count and every reader must compare it, and a reader that forgets takes one dish for another without any error.
- **The world number as the handle**: two dishes of different screens share a number.

## Consequences

- `WorldClient` sets no limit on how many dishes there are. `SimCore` refuses a dish past its table (`GpuLayout.D_MAX`) and that refusal comes back like one for want of memory; the limits the player meets are the interface's (`Game.MAX_DISHES`, `MemoryMode.max_dishes`).
- A handle is no index into anything. `SimThread` maps it to the core's row (`SimThread.MappedDish`), which `SimCore` does give out again.
