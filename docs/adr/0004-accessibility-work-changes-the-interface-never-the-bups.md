# Accessibility work changes the interface, never the bups

Accessibility work makes the interface readable for every player: contrast, reduced motion, sizes, nothing told by colour alone. A bup's colour is not interface. It is a neutral heritable marker that selection never acts on: every mutation nudges it (`Genome.HUE_STEP`), so lines drift apart in colour as they evolve, and the colours are what the simulation shows of that drift. So accessibility work never alters bups' colours or behaviour. What a player needs to read is the interface's job, and a player who cannot tell two bup colours apart loses a picture of the drift, not a control or a rule.

## Considered options

- **Colour-blind-safe founder colours**: mutation moves each line away from its founder's colour (the spread over time is in `scripts/model/genome.gd`), so a run starts safe and drifts out of it.
- **Holding the drift to colour-blind-safe colours**: fewer colours to drift through means fewer lines told apart by eye, for every player.
