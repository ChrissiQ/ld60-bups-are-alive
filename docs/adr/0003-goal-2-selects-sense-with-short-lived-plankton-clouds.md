# Goal 2 selects sense with short-lived plankton clouds

Sense costs upkeep (`Bup.SENSE_UPKEEP`), so a goal about it needs nutrient that a sensing bup reaches first: patches that appear at random and fade, which a bup steering up the slope reaches while they are rich and a drifting one reaches late. Real chemotactic bacteria gain this way: in the short-lived patches that lysing algae and sinking particles leave in the sea, they take up to several times the nutrient non-motile cells get (@Stocker2008). So goal 2 (Keen Senses) feeds the dish with a plankton bloom in open water: plankton burst at random places and times into clouds that spread and fade. Keeping those clouds steep on a big dish is what [0002](0002-clouds-stay-off-the-grid-until-it-resolves-them.md) is for.

## Considered options

- **Soft agar (a swim plate)**: selecting E. coli for faster spreading through soft agar evolves run speed and growth rate (@Fraebel2017), so a goal there would reward speed and growth and tell a misleading story about sense.
- **A gut**: the mouse gut selects E. coli that cannot swim and that grow faster on its sugars (@Leatham2005).
- **Picking the front-runners again and again** (the player moves the bups that arrive first to a fresh dish): the player does the selecting, and it selects speed along with sense.
- **A flow or a moving plume**: a cost every step, against top speed at x10,000.

## Consequences

- Whether the goal can be reached depends on how long a cloud stays steep enough to climb: the medium's thickness, husks and `Plankton.UNITS` all change it. From stage 2, 10 seeds each, capped near 600 h [measured]:
  - Water with no husks: 0 of 10. A thicker medium: x4 3 of 10, x25 10 of 10 (126 h), x100 76 h.
  - Water with rich husks (about 6,000 units each, leaked over about 3 h): 10 of 10, median 144 h. Small husks (300 to 1,500 units) leaking alone: 0 of 10.
  - Bups that feed on touching a husk have no use for sense: 4 of 11.
  - The default dish (water, both husks) is not measured.
- Sense is selected only while the bloom leaves the bups short of nutrient. With N bups on A mm², that is below about 0.27 N/A plankton per mm² a day, and 0.03 to 0.13 N/A worked (0.125 to 0.5 on a 90 mm dish of 100,000 bups). A bloom of 1 or more there over-feeds them, the medium saturates and only metabolism is selected [measured].
