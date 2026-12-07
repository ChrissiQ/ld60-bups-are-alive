# All dishes share one world clock

The dishes in a world are compared as an experiment's arms: a line split by the pipette, or dishes started side by side with one thing changed, mean something only when they have run for the same time. So every running dish advances together, with one step length for the whole world (`Governor`), and when the machine cannot keep up the whole world slows (`Main.achieved_speed`) instead of the big dishes falling behind the small ones. A dish that joins, or comes back from the freezer, starts at the world's time.

## Considered options

- **A clock for each dish, each as fast as the machine allows**: a small dish would run ahead of a big one, so dishes would be compared after times set by how hard each is for the machine, not by the experiment.

## Consequences

- One costly dish slows every dish. Freezing it (`Main.freeze_dish`) takes its cost out of the world.
