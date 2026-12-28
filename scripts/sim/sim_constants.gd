class_name SimConstants
extends RefCounted
## The simulation defines no numbers of its own. Every constant the pooled world's kernels use is
## gathered here from the scripts that document it (biology.gd, bup.gd, genome.gd, medium.gd, start_conditions.gd) and
## handed over once (SimCore loads it into the P slots and tables named in gpu/gpu_layout.gd). Add a
## constant by adding it to this dictionary and to the layout's P table, never by writing the value in a kernel.

## Every constant in build() is one of these two lists, and the test (tests/motion_table_test.gd) fails for one that is in
## neither. This is how a new constant gets a decision: does the real run-and-tumble swimming read it? The coarse motion of
## long steps is measured from that swimming (scripts/model/motion_table.gd, made by tools/gen_motion_table.gd), so a change to
## any of the first list makes the table stale, and the test says so (see MotionFingerprint).
const MOTION_INPUTS := [
	"tumble_base", "chemotaxis_gain", "tumble_up_factor", "tumble_seconds", "tumble_turn_mean", "tumble_turn_spread",
	"rotational_diffusion", "memory_short", "memory_long",
]
## The rest, and why none of them is a motion input: the table is measured per unit of speed and as a function of the
## slope a swimmer faces (speed times the log-gradient) and the error of its estimate of it, so what makes either of
## those (the gradient and sense constants, the detection floor, which the measurement keeps far below) is not an input
## but a way of reading the table; and nothing else touches swimming.
const OTHER_CONSTANTS := [
	"detection_floor", "noise_reference", "gradient_noise", "reference_sense", "reference_size", "motion_step", "motion_structure", "cloud_handover", "cloud_cut", "steering_window", "fine_step",
	"diffusion", "field_target_spacing", "field_min_across", "field_max_across", "nutrient_energy", "max_squares",
	"diffuse_interval", "diffuse_accuracy", "division_spread", "death_rate", "death_release", "growth_rate", "cost_per_mass", "reserve_per_mass",
	"floor_per_mass", "base_upkeep", "maintenance_per_mass", "drag_upkeep", "sense_upkeep", "uptake_per_mass",
	"half_saturation", "mass_um", "width", "trait_mutations", "harmful_mutations", "compensatory_mutations", "starve_maintenance", "starve_still", "starve_swim", "starve_death_rate", "starve_death_exponent", "starve_min_mass_share", "acetate_slope", "acetate_threshold", "acetate_uptake", "key_potentiation_rate", "key_rate", "key_factor", "key_cost", "reach_rate", "reach_cost", "reach_factor_1", "reach_factor_2", "reach_factor_3", "donor_gain", "donor_loss", "donor_cost", "contact_um", "conj_rate", "conj_continue", "mutator_rate", "mutator_down_share", "mutator_fold_weak", "mutator_fold_strong", "mutator_fold_top",
	"lethal_fraction", "harm_shape", "mean_harm", "mean_repair", "max_harm", "hue_step", "sat_step", "val_step", "val_min",
	"add_mass_factor", "min_length_px", "min_width_px", "max_trail_px", "founder_hue", "founder_sat", "founder_val",
	"gene_min", "gene_max", "gene_step", "motion_s", "motion_e", "motion_drift", "motion_d_along", "motion_d_across",
	"motion_d_flat",
]

static var _applied := false


## Checks in a debug game that the motion table is current; safe to call as often as you like.
static func apply() -> void:
	if _applied:
		return
	_applied = true
	if OS.is_debug_build() and not MotionFingerprint.constants_current():  # (the full check is in the tests)
		push_error("the motion table is stale: a constant of the real swimming has changed since it was measured (run tools/gen_motion_table.gd)")


static func build() -> Dictionary:
	var gene_min := []
	var gene_max := []
	var gene_step := []
	for gene in Genome.GENES:  # the kernels index genes in this order
		gene_min.append(Genome.GENES[gene][0])
		gene_max.append(Genome.GENES[gene][1])
		gene_step.append(Genome.GENES[gene][2])
	return {
		"diffusion": Biology.NUTRIENT_DIFFUSION,
		"field_target_spacing": Medium.FIELD_TARGET_SPACING,
		"field_min_across": Medium.FIELD_MIN_ACROSS,
		"field_max_across": Medium.FIELD_MAX_ACROSS,
		"nutrient_energy": Medium.NUTRIENT_ENERGY,
		"max_squares": StartConditions.MAX_SQUARES,
		"motion_step": Bup.MOTION_STEP,
		"motion_structure": Bup.MOTION_STRUCTURE,
		"cloud_handover": Medium.CLOUD_HANDOVER,
		"cloud_cut": Medium.CLOUD_CUT,
		"steering_window": Bup.STEERING_WINDOW,
		"fine_step": Bup.FINE_STEP,
		"diffuse_interval": Medium.DIFFUSE_INTERVAL,
		"diffuse_accuracy": Medium.DIFFUSE_ACCURACY,
		"division_spread": Bup.DIVISION_SPREAD,
		"death_rate": Biology.DEATH_PER_SECOND,
		"death_release": Biology.DEATH_RELEASE,
		"growth_rate": Bup.GROWTH_RATE,
		"cost_per_mass": Bup.COST_PER_MASS,
		"reserve_per_mass": Bup.RESERVE_PER_MASS,
		"floor_per_mass": Bup.FLOOR_PER_MASS,
		"base_upkeep": Bup.BASE_UPKEEP,
		"maintenance_per_mass": Bup.MAINTENANCE_PER_MASS,
		"drag_upkeep": Bup.DRAG_UPKEEP,
		"sense_upkeep": Bup.SENSE_UPKEEP,
		"uptake_per_mass": Bup.UPTAKE_PER_MASS,
		"half_saturation": Bup.HALF_SATURATION,
		"detection_floor": Bup.DETECTION_FLOOR,
		"noise_reference": Bup.NOISE_REFERENCE_CONC,
		"gradient_noise": Bup.GRADIENT_NOISE,
		"reference_sense": Bup.REFERENCE_SENSE,
		"reference_size": Bup.REFERENCE_SIZE,
		"mass_um": Bup.MASS_UM,
		"width": Biology.WIDTH,
		"tumble_base": Bup.TUMBLE_BASE,
		"chemotaxis_gain": Bup.CHEMOTAXIS_GAIN,
		"tumble_up_factor": Biology.TUMBLE_UP_FACTOR,
		"tumble_seconds": Biology.TUMBLE_SECONDS,
		"tumble_turn_mean": Biology.TUMBLE_TURN_MEAN,
		"tumble_turn_spread": Biology.TUMBLE_TURN_SPREAD,
		"rotational_diffusion": Biology.ROTATIONAL_DIFFUSION,
		"memory_short": Biology.MEMORY_SHORT,
		"memory_long": Biology.MEMORY_LONG,
		"trait_mutations": Genome.TRAIT_MUTATIONS,
		"harmful_mutations": Genome.HARMFUL_MUTATIONS,
		"compensatory_mutations": Genome.COMPENSATORY_MUTATIONS,
		"starve_maintenance": Biology.STARVE_MAINTENANCE,
		"starve_still": 1.0 - Biology.STARVE_SWIM_SHARE,
		"starve_swim": Biology.STARVE_SWIM_SHARE / (Biology.SWIM_SPEED * Biology.SWIM_SPEED),  # (per speed gene squared)
		"starve_death_rate": Biology.STARVE_DEATH_RATE,
		"starve_death_exponent": Biology.STARVE_DEATH_GROWTH_HOURS * Bup.GROWTH_RATE * 3600.0,  # (per unit of the metabolism gene: the growth rate per hour of a bup that has it)
		"starve_min_mass_share": Biology.STARVE_MIN_MASS_SHARE,
		"acetate_slope": Biology.ACETATE_SLOPE,
		"acetate_threshold": Biology.ACETATE_THRESHOLD,
		"acetate_uptake": Biology.ACETATE_UPTAKE,
		"key_potentiation_rate": Genome.KEY_POTENTIATION_RATE,
		"key_rate": Genome.KEY_RATE,
		"key_factor": Genome.KEY_FACTOR,
		"key_cost": Genome.KEY_COST,
		"reach_rate": Genome.REACH_RATE,
		"reach_cost": Genome.REACH_COST,
		"reach_factor_1": Genome.REACH_FACTOR_1,
		"reach_factor_2": Genome.REACH_FACTOR_2,
		"reach_factor_3": Genome.REACH_FACTOR_3,
		"donor_gain": Genome.DONOR_GAIN,
		"donor_loss": Genome.DONOR_LOSS,
		"donor_cost": Genome.DONOR_COST,
		"contact_um": Genome.CONTACT_UM,
		"conj_rate": Genome.CONJ_RATE,
		"conj_continue": Genome.CONJ_CONTINUE,
		"mutator_rate": Genome.MUTATOR_RATE,
		"mutator_down_share": Genome.MUTATOR_DOWN_SHARE,
		"mutator_fold_weak": Genome.MUTATOR_FOLD_WEAK,
		"mutator_fold_strong": Genome.MUTATOR_FOLD_STRONG,
		"mutator_fold_top": Genome.MUTATOR_FOLD_TOP,
		"lethal_fraction": Genome.LETHAL_FRACTION,
		"harm_shape": Genome.HARM_SHAPE,
		"mean_harm": Genome.MEAN_HARM,
		"mean_repair": Genome.MEAN_REPAIR,
		"max_harm": Genome.MAX_HARM,
		"min_length_px": Bup.MIN_VISIBLE_LENGTH_PX,
		"min_width_px": Bup.MIN_VISIBLE_WIDTH_PX,
		"max_trail_px": Bup.MAX_TRAIL_PIXELS,
		"founder_hue": Genome.founder()["hue"],
		"founder_sat": Genome.founder()["sat"],
		"founder_val": Genome.founder()["val"],
		"hue_step": Genome.HUE_STEP,
		"sat_step": Genome.SAT_STEP,
		"val_step": Genome.VAL_STEP,
		"val_min": Genome.VAL_MIN,
		"add_mass_factor": Bup.ADD_MASS_FACTOR,
		"gene_min": gene_min,
		"gene_max": gene_max,
		"gene_step": gene_step,
		"motion_s": MotionTable.S_AXIS,
		"motion_e": MotionTable.E_AXIS,
		"motion_drift": MotionTable.DRIFT,
		"motion_d_along": MotionTable.D_ALONG,
		"motion_d_across": MotionTable.D_ACROSS,
		"motion_d_flat": MotionTable.D_FLAT,
	}
