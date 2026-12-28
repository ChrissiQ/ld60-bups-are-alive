// The end of `swim` (`include/swim.glsl`, which includes this inside the function, after the bup has moved): the bup pays its upkeep and grows. It
// reads that function's d, b, speed, sense, metab, donor, drag, size and delta, and changes its energy and mass. It is a file of its own because
// nothing here moves a bup: the motion table's code hash covers `include/swim.glsl`, so a change to what living costs leaves the table as it is.

	// then it pays its upkeep and grows (with the stationary phase on, a bup at the growth floor, which goes with its mass, pays only the starving maintenance, from the
	// reserve and then from its body)
	if (((DPU(d, DP_FLAGS) >> DPF_STATIONARY) & 1u) != 0u && energy <= P[P_FLOOR_PER_MASS] * mass) {
		energy -= P[P_STARVE_COST] * (P[P_STARVE_STILL] + P[P_STARVE_SWIM] * speed * speed) * mass * delta;
		if (energy < 0.0) { mass += energy / P[P_COST_PER_MASS]; energy = 0.0; }
		BUPS[b + R_ENERGY] = energy; BUPS[b + R_MASS] = mass;
		return;
	}
	float upkeep = DPF(d, DP_UPKEEP_SCALE) * (P[P_BASE_UPKEEP] + P[P_MAINTENANCE_PER_MASS] * mass) + drag * size + P[P_SENSE_UPKEEP] * sense;
	energy -= upkeep * delta;
	float spare = energy - P[P_FLOOR_PER_MASS] * mass;  // (what growth can spend; the mass it adds raises the floor)
	if (spare > 0.0) {
		int rl = int(BUPS[b + R_REACH] + 0.5);
		float raised = float((rl & 3) + ((rl >> 2) & 3) + ((rl >> 4) & 3) + ((rl >> 6) & 3));
		float share = (donor > 0.5 ? 1.0 - P[P_DONOR_COST] : 1.0) * max(0.2, 1.0 - P[P_REACH_COST] * raised) * (((rl >> 8) & 3) == 2 ? 1.0 - P[P_KEY_COST] : 1.0);  // (what the F factor, raised ceilings and the acetate key leave of its growth)
		float cost = P[P_COST_PER_MASS] / share;  // (so each unit of body costs the bup that much more: it loses the share when food is short too)
		float grow = min(P[P_GROWTH_RATE] * metab * mass * delta * share, spare / (cost + P[P_FLOOR_PER_MASS]));
		energy -= grow * cost;
		mass += grow;
	}
	BUPS[b + R_ENERGY] = energy; BUPS[b + R_MASS] = mass;
