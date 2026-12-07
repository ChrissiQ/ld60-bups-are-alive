class_name Bup
extends RefCounted
## What a bup is, as numbers and formulas. The living bups themselves are in the pooled GPU world
## (scripts/sim/sim_core.gd, gpu/kernels_life.gd), which reads every constant here through scripts/sim_constants.gd.
##
## A bup takes nutrient into an energy reserve, grows exponentially as fast as its metabolism and
## reserve allow, and divides once it has added a fixed amount of mass since birth (the "adder":
## Campos 2014, Taheri-Araghi 2015). It finds nutrient by chemotaxis on the concentration it senses
## (Berg & Brown 1972). Motion has two forms of one model: at slow playback it really runs and
## tumbles, once a second or so; at fast playback a step spans many runs, so it moves as what a
## run-and-tumble walker averages to: a random walk with the same effective diffusion, plus a drift
## up the gradient (the drift-diffusion limit, the standard coarse-graining of run and tumble).
## Everything runs in real time and real micrometres (see Biology for each number's source).

const MASS_UM := 0.25  ## µm of body length per unit of mass: newborn (mass 8) 2 µm, dividing (16) 4 µm
const REFERENCE_MASS := 12.0  ## a typical mass, which the energy budget below is expressed at
const REFERENCE_SIZE := 4.0  ## the founders' size (sqrt of mass) at division, where the sense gene is exact
const REFERENCE_SENSE := 50.0
const ADD_MASS_FACTOR := 0.5  ## a bup adds this times its size gene squared before dividing
const DIVISION_SPREAD := 0.03  ## how unevenly a division splits the mother: the daughters' sizes vary a few percent
# A bup is drawn at its true size, unless that would be too small to see: each bup on its own is then drawn at
# the least that shows. (The simulation does it as it builds the picture.)
const MIN_VISIBLE_LENGTH_PX := 2.0  ## no bup is drawn shorter than this many screen pixels ...
const MIN_VISIBLE_WIDTH_PX := 1.0  ## ... or thinner than this
const MAX_TRAIL_PIXELS := 80.0  ## the longest trail a fast bup is drawn with, in screen pixels

# Energy is in arbitrary units, fixed by this: building one unit of mass costs COST_PER_MASS.
const COST_PER_MASS := 4.0
const GROWTH_RATE := 0.6931471805599453 / Biology.DOUBLING_SECONDS  ## per second at metabolism 1
const FAST_BUDGET := COST_PER_MASS * GROWTH_RATE * REFERENCE_MASS  ## energy per second of a bup growing flat out
const RESERVE_PER_MASS := 8.0  ## how much energy a body can store; surplus intake is lost
const MAINTENANCE_FLOOR := 5.0  ## growth never spends the reserve below this
const BASE_UPKEEP := 0.5 * Biology.MAINTENANCE_SHARE * FAST_BUDGET
const MAINTENANCE_PER_MASS := 0.5 * Biology.MAINTENANCE_SHARE * FAST_BUDGET / REFERENCE_MASS
const DRAG_UPKEEP := Biology.MOTILITY_SHARE * FAST_BUDGET / (Biology.SWIM_SPEED * Biology.SWIM_SPEED * 3.464)  ## swimming costs speed squared, and drag grows with size (3.464 = sqrt(REFERENCE_MASS))
const SENSE_UPKEEP := Biology.SENSING_SHARE * FAST_BUDGET / REFERENCE_SENSE
## The most nutrient a bup takes in per second at saturating concentration and metabolism 1, per unit of mass [derived]. A bup keeps a
## fixed width as it lengthens (Biology.WIDTH, MASS_UM), so its membrane area and its volume both grow in step with its length, which is
## its mass: a surface-limited and a volume-limited uptake are then the same law, and intake and the growth it feeds (which is also
## proportional to mass) stay in proportion at every size. The 1.5 is the headroom at the reference mass, a game choice. Glucose uptake increasing
## with surface area is the prevailing view, though in single cells increasing size does not accelerate glucose metabolism (@Glover2022); no measurement of one
## growing rod's uptake against its size is cited here. The nearest is across evolved E. coli clones, whose whole-cell metabolism rose
## more slowly than volume (exponent 0.38, @Marshall2022); it compares genotypes, not one cell as it elongates.
const UPTAKE_PER_MASS := 1.5 * FAST_BUDGET / REFERENCE_MASS
const HALF_SATURATION := 0.002  ## concentration (energy per µm^2) at which uptake is half its maximum (Monod); real Ks is far below the concentrations a culture grows in [memory: micromolar vs millimolar]

const DETECTION_FLOOR := HALF_SATURATION / 20.0  ## concentrations below this make no impression: receptors sense from far below the half-saturation of uptake
# Receptors count molecules, so there is a limit to how well a bup can tell that the concentration
# is changing (Berg & Purcell 1977; Mora & Wingreen 2010): the error in its estimate of the
# change falls with the square root of the concentration and with the receptor array, which
# grows with the sense gene. A bup with poor senses cannot resolve a shallow gradient.
const GRADIENT_NOISE := 0.04  ## error of the estimated change at the reference concentration and range (a game choice: how noisy a founder's senses are, which is what makes the sense gene worth having; scaling it down with the stronger chemotaxis gain nearly stops sense from evolving)
const NOISE_REFERENCE_CONC := HALF_SATURATION  ## where receptors are about half occupied, so the estimate is at its best

# Chemotaxis, after Berg & Brown (1972) and Segall, Block & Berg (1986): it tumbles about once a
# second; swimming up a gradient makes runs longer, and swimming down one does not shorten them.
const TUMBLE_BASE := 1.0 / Biology.RUN_SECONDS
const CHEMOTAXIS_GAIN := 64.0  ## how strongly an improving signal suppresses tumbling. Fitted so that a swimmer with no sensing noise climbs a gentle log-gradient as E. coli does: the decay constant v_d/D within 0.6-1.2x of Kalinin, Jiang, Tu & Wu 2009 (Fig. 6, read from the figure) at 0.025-0.2 %/µm, and chi = v_d/gradient within ~1.25x of Mattingly et al. 2021 (4300 µm²/s at 0.01-0.04 %/µm). A gain of 8 gives a climb ~10x too weak. The molecular gain (kinase amplification x the motor's cooperativity) is of order 100 or more [memory]; 64 is a fit, not a derivation.
const MOTION_STEP := 3.0  ## the longest motion sub-step on a fine nutrient grid, in seconds: a swimmer must not jump farther than a gradient is wide (~50-100 µm; a bup diffuses ~40 µm in 3 s). On a coarser grid it grows, see MOTION_STRUCTURE
const MOTION_STRUCTURE := 500.0  ## µm: the size of the smallest structure in the nutrient worth looking for (a plankton cloud: a patch of 250 µm radius, spread by hours of diffusion). Where grid cells are bigger than this the motion sub-step grows with the square of the cell since a bup sees no more by looking again after moving a short way across one
const STEERING_WINDOW := 3600.0  ## seconds of swimming over which the steering readout asks whether a bup ends up further up the slope: an hour, about a generation and a half. Shorter and nearly every bup reads blind (a minute of drift is lost in its random walk wherever the slope is gentle); at an hour the words spread from blind where it is flat to sure on a cloud's flank (measured on 10 mm and 90 mm dishes at 100 h: about 40% blind, 30% faint, 15% clear, 15% sure)
const FINE_STEP := 0.25  ## steps this short or shorter follow individual runs and tumbles
# How a swimmer moves over many runs at once (long steps, fast playback) is not set here: it is measured from the run-and-tumble
# model above (the constants of Biology and this file), by tools/gen_motion_table.gd, into scripts/motion_table.gd. A change to
# a constant of the swimming makes that table stale; tests/motion_table_test.gd says so.


## The mass a bup of this genome adds before dividing.
static func mass_to_add(genome: Dictionary) -> float:
	var r: float = genome["size"]
	return ADD_MASS_FACTOR * r * r


## The size word in a bup's default name, going by the size its genome grows to. Only BupNames uses this:
## to show a bup's name, ask the dish (`Dish.bup_name`).
static func title_for(size_gene: float) -> String:
	return Strings.t("bups.small") if size_gene < 3.5 else (Strings.t("bups.large") if size_gene > 5.5 else Strings.t("bups.medium"))
