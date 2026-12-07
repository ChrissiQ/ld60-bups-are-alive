class_name Medium
extends RefCounted
## The nutrient in the dish's medium, as numbers: the unit it is counted in, how unevenly it is put in, the grid that holds it, how
## often and how finely its diffusion is solved, and how a plankton's burst is kept as a cloud before the grid takes it over. How
## thick the medium is, and so how fast the nutrient diffuses, is in Biology.

const NUTRIENT_ENERGY := 16.0  ## the energy in one unit of nutrient: the unit of every feed, dose and source
const NUTRIENT_PATCHINESS := 0.2  ## how uneven the nutrient put into the dish is: the spread of its density as a share of the mean, richer and poorer patches within patches at every scale [choice: no measured scale; gentle: patches you can see without starving a founder's neighbourhood]
const CONCENTRATION_PER_DENSITY := NUTRIENT_ENERGY / 1.0e6  ## the concentration (energy per µm²) that one unit of nutrient per mm² makes: the field holds concentrations, so a density chosen in units/mm² goes in as it is
const FIELD_TARGET_SPACING := 25.0  ## µm: plumes at the real diffusion are 50-100 µm wide, so a 25 µm grid resolves them
const FIELD_MIN_ACROSS := 48  ## small dishes keep a fine grid (a 300 µm dish gets 12.5 µm grid squares)
const FIELD_MAX_ACROSS := 100  ## a cost limit: the solve takes time in proportion to the grid squares (about 0.1 ms for this grid, once per step), and top playback speed depends on it
const DIFFUSE_INTERVAL := 5.0  ## seconds between solves of the nutrient field's diffusion (implicit, so long steps are fine)
const DIFFUSE_ACCURACY := 0.004  ## the most D dt / square^2 one solve of the diffusion is allowed (how far the nutrient spreads in it, in cells): a longer stretch is solved in pieces, down to DIFFUSE_INTERVAL.
const CLOUD_HANDOVER := 0.5  ## a plankton's nutrient is kept as a Gaussian cloud until its sigma is this share of a grid cell, then given to the grid
const CLOUD_CUT := 0.1  ## a cloud is looked for out to where it falls to this share of the detection floor (about 3-4 sigma): beyond, it is nothing a bup can tell from the medium or use


## The nutrient the feed adds every second, as a concentration, for a feed of `density` units to each mm² every hour.
static func feed_per_second(density: float) -> float:
	return density * CONCENTRATION_PER_DENSITY / 3600.0
