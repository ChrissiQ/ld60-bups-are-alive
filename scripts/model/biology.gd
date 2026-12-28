class_name Biology
extends RefCounted
## Every real-world number the simulation is built on, in micrometres and seconds, and where it
## comes from. The simulation clock runs in these seconds (see SimClock); the player's playback
## speed multiplies it. Nothing here is sped up for the game: when a number is a game decision it
## says "choice". Provenance tags:
##   [search]  taken from a source: `@Key` cites its entry in docs/sources.md (older lines still name it in prose)
##   [memory]  recalled, NOT checked against a source: treat as unverified
##   choice    a game decision, not biology

# --- Swimming: E. coli in liquid ------------------------------------------------------------
const SWIM_SPEED := 20.0  ## µm/s [search: @Fraebel2017, runs at ~20 µm/s]
const RUN_SECONDS := 1.0  ## mean run before a tumble in a uniform medium [search: @Fraebel2017, runs of 0.5 to 1 s; @Taute2015 measured 0.64 s]
const TUMBLE_SECONDS := 0.1  ## a tumble [search: @Fraebel2017, ~0.1 s; @Taute2015 measured 0.19 s]
const TUMBLE_TURN_MEAN := 1.19  ## radians, about 68 degrees [search: @Taute2015, which gives 68 degrees as the earlier value and measured 57]
const TUMBLE_TURN_SPREAD := 0.68  ## radians, about 39 degrees [search: @Dvoriashyna2021 gives the earlier measurement as 68 ± 36 degrees, 0.63 rad]
const ROTATIONAL_DIFFUSION := 0.55  ## rad per sqrt(s), i.e. a rotational diffusion of 0.15 rad^2/s [memory]
const TUMBLE_UP_FACTOR := 0.15  ## tumble rate falls to this fraction while climbing, so runs are ~7x longer; strong ramps suppress tumbling by far more than 3x [memory: @Block1983 gives intervals up to three times as long after a step up, and no figure for ramps]
# The response to a change in concentration is biphasic: a fast positive lobe, then a negative
# one, back to baseline within ~5 s [search: @Segall1986: the past second weighs positively, the
# 3 s before it negatively]. It is modelled as a fast average (the motor's response, a few tenths
# of a second) minus a slower one (adaptation). Setting both to the lobes' full extents (1 s and
# 3 s) would make the response peak too late to steer a ~1 s run: the signal then reflects the
# previous run, and drift falls to a few percent (derivation: de Gennes 2004, "internal delays"
# [memory, unverified], and @Clark2005 on this trade-off).
const MEMORY_SHORT := 0.3  ## s
const MEMORY_LONG := 2.0  ## s

# --- The medium ------------------------------------------------------------------------------
const MEDIUM_THICKNESS := 25.0  ## how many times thicker than water the medium is (viscosity): nutrient diffuses that many times slower (Stokes-Einstein). Swimming is left as it is [choice]
const WATER_DIFFUSION := 600.0  ## µm^2/s, glucose in water [memory]
const NUTRIENT_DIFFUSION := WATER_DIFFUSION / MEDIUM_THICKNESS  ## µm^2/s

# --- Body ------------------------------------------------------------------------------------
const BIRTH_LENGTH := 2.0  ## µm [search: length 2.6-4.0 µm reported; 2 at birth is typical]
const WIDTH := 0.9  ## µm [search: diameter 0.68-1.04 µm]

# --- Growth and upkeep -----------------------------------------------------------------------
const DOUBLING_SECONDS := 2400.0  ## 40 min, glucose minimal medium at 37 C [search: BioNumbers]
const MAINTENANCE_SHARE := 0.05  ## maintenance as a share of the fast-growth energy budget; small in E. coli [search: Pirt-style maintenance is a small component], 5% is a choice
const MOTILITY_SHARE := 0.03  ## cost of swimming at the founders' speed, share of the same budget [search: @Ni2020, several percent of the protein and energy budget]
const SENSING_SHARE := 0.005  ## cost of the founders' chemoreceptors, same basis [choice: chemotaxis signalling is "a lesser extent" than flagella, per the same source]
const DEATH_RELEASE := 0.25  ## share of a dead bup's body (its mass at COST_PER_MASS) that returns to the medium as nutrient the others can eat; a bup rebuilds that share, since eating has no loss of its own, so this is the net new biomass per dead one [search: new cells per dead cell, E. coli 0.12-0.23 (@Biselli2020), 0.28 (Middelboe 2003, lysate of a marine bacterium), 0.2-0.33 (Mason & Hamer 1987, per carbon released); 20-65% of lysate carbon is used within hours and 2-5% stays refractory for months (Kitayama 2007)]. The reserve is not returned. A bup displaced at the limit and one the player erases return nothing
const NEIGHBOURS := 30  ## bups in a neighbourhood when a dish is at its limit: the room for growth at the limit is taken from the neighbourhood where the growth is, one of a grid of equal blocks of the dish [choice: a block of 120 behaved nearly the same, a smaller one is noisier for no gain]
const HUSK_SECONDS := 10800.0  ## with husks on (an advanced option), a dead bup leaks its nutrient back over this lifetime (an exponential leak: most of it in the first hours, the last of it after nine) instead of all at once [choice: Mason & Hamer 1987 saw about half of the soluble contents of lysed cells used by growing bacteria within 5 h, and the cell debris that holds the rest dissolves more slowly (their model's rate for particulates is 0.05 per hour, a lifetime of 20 h, an input rather than a measurement); 3 h is where the husk tests matched the thick medium]
# --- Starvation (the stationary phase, an option of free mode: see StartConditions.stationary_phase) ---
# A starving E. coli stops growing (the stringent response), shrinks, and its viability decays exponentially: a constant death rate set by
# its maintenance and by how much of the dead cells' bodies the living recover (@Schink2019; @Biselli2020: death rates
# of 0.25-0.59 per day, maintenance of 0.16-0.81 fmol glycerol per cell per day, 12-23% of a dead cell recovered, about eight dead cells per new one).
const STARVE_MAINTENANCE := 0.08 / 86400.0  ## per second, as a share of the body's energy (its mass at COST_PER_MASS) [search: the maintenance of a starving cell is 3-14% of its body a day (derived from @Biselli2020); 8% is about the middle]
const STARVE_SWIM_SHARE := 0.35  ## the share of a starving bup's maintenance that is its swimming, at the founders' speed (SWIM_SPEED); it goes with speed squared, and the death rate goes with the sum too, which is a choice of the game: a starved culture dies faster when its upkeep is higher (@Schink2019), and how much swimming adds is the game's own. A founder pays and dies as STARVE_MAINTENANCE and STARVE_DEATH_RATE say [search: @Keegstra2026, 35% in a starving marine Vibrio; the same measurement gives E. coli about as much power spent on swimming, but no share. The full swimming cost of a fed bup (MOTILITY_SHARE) would burn 75% of the body a day, [derived]]
const STARVE_DEATH_RATE := 0.22 / 86400.0  ## per second at a growth rate of nothing: the prefactor of the death rate of starving cells, 0.21-0.23 per day [search: @Biselli2020]
const STARVE_DEATH_GROWTH_HOURS := 0.95  ## the death rate grows as exp(this x the growth rate before starvation, per hour): cells that grew faster die faster, 0.9-1.0 hours [search: @Biselli2020]
const STARVE_MIN_MASS_SHARE := 0.25  ## a starving bup that has digested itself down to this share of its birth mass dies [choice: starved cells dwindle (Navarro Llorens et al. 2010, dwarfing) with no measured floor]
# --- Overflow: acetate as a second nutrient ---
# A fast-growing E. coli lets go of acetate (threshold-linear in its growth rate: @Basan2015; in MG1655 from about 0.27 per hour, 8.5% of the glucose
# carbon at 0.51 per hour: @Valgepea2010) and takes it up again when glucose is short (growth on acetate alone is 0.27-0.45 per hour, 30-60% of glucose's:
# @Pinhal2019; @Basan2020). Acetate does not slow growth at the concentrations a dish reaches (unchanged to 8 mM, 6% lower at 10 mM, half at about
# 100 mM at neutral pH: @Enjalbert2017; @Millard2023; @Pinhal2019), so no inhibition is modelled.
const ACETATE_THRESHOLD := 0.27  ## per hour: the growth rate (the one the bup's intake could sustain) above which a bup lets go of acetate [search: @Valgepea2010, @Nahku2010: onset 0.27-0.34 per hour in MG1655]
const ACETATE_SLOPE := 0.354  ## share of the nutrient taken in that is let go as well (the bup keeps its whole gain: the yield per glucose does not fall, @Valgepea2010) per (per hour) of growth rate above the threshold: 8.5% at 0.51 per hour [search: @Valgepea2010, derived]
const ACETATE_UPTAKE := 0.45  ## the most a bup takes up of acetate, as a share of its glucose uptake rate [search: growth on acetate is 30-60% of that on glucose: @Pinhal2019, @Basan2020]
const DEATH_PER_SECOND := 1.0e-6  ## death from causes other than starvation while growing: negligible [search: @Biselli2020 ties death to starvation, not growth]

# --- Mutation (see Genome for the argument) -------------------------------------------------
const REAL_MUTATIONS_PER_DIVISION := 0.003  ## per genome [search: @Drake1991, a mean of 0.0033 over several microbes; @Lee2012 measured 0.001 in E. coli]
