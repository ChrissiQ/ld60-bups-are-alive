// Division, death and mutation (after uptake), for one slot (SURV and KID are 0 for a slot that holds no bup). A bup dies of an empty reserve or by
// chance; one that has grown enough divides: the daughter, if not lethally mutated, is written into CHILD at the parent's index; SURV and KID mark
// who is kept and who has a child. A population that would pass the limit loses a share each step. The share is what the step's growth is expected to
// carry over the limit: the last step's growth (DS_GROWTH) added to the count now. Trimming only what is already over leaves the count a step's births
// above the limit. What is already over the limit is taken evenly from the dish; the rest is taken by neighbourhood (`include/nearby.glsl`): a bup's
// chance of it is the dish's times how much faster than the dish's average the growth per bup is in its neighbourhood, so the room for growth is
// taken near where the growth is. With no growth counted it is all even. A dish of one neighbourhood (a low limit) loses exactly the number of bups
// to take, drawn evenly, and never its last one: with a chance for each bup, chance alone could empty so small a dish. The energy ledger (LEDGER)
// takes what a death does not give back (the reserve and the body less P_DEATH_GIVE x the mass of a death by starvation or chance, all of a trimmed
// bup), a lethal daughter's share, and a daughter's reserve past what her mass holds.

#include "include/nearby.glsl"

float gamma_big(float shape, inout uint s) {
	float d = shape - 0.3333333, c = 1.0 / sqrt(9.0 * d);
	for (int it = 0; it < 64; it++) {
		float x = gauss(s);
		float v = 1.0 + c * x;
		if (v <= 0.0) continue;
		v = v * v * v;
		float u = max(u01(s), 1e-12);
		if (log(u) < 0.5 * x * x + d - d * v + d * log(v)) return d * v;
	}
	return d;
}
float gamma_(float shape, inout uint s) {
	if (shape < 1.0) { float g = gamma_big(shape + 1.0, s); return g * pow(max(u01(s), 1e-12), 1.0 / shape); }
	return gamma_big(shape, s);
}
int poisson(float mean, inout uint s) {
	float lim = exp(-mean); int count = 0; float p = u01(s);
	while (p > lim && count < 400) { count++; p *= u01(s); }
	return count;
}
void drift(inout float hue, inout float sat, inout float val, inout uint s) {  // (the colour is a neutral marker: every counted mutation moves it)
	hue = fract(hue + gauss(s) * P[P_HUE_STEP]); sat = clamp(sat + gauss(s) * P[P_SAT_STEP], 0.0, 1.0); val = clamp(val + gauss(s) * P[P_VAL_STEP], P[P_VAL_MIN], 1.0);
}
void life_slot(uint i, uint d, uint l) {
	SURV[i] = 0u; KID[i] = 0u;
	if (d == NO_DISH) return;
	uint n_now = DS(d, DS_COUNT);
	if (l >= n_now) return;
	uint b = i * RECORD_WORDS;
	uint s = DISH_STREAM(d, l, 777U);  // (this dish's stream, this step, this bup)
	float energy = BUPS[b + R_ENERGY], mass = BUPS[b + R_MASS], birth = BUPS[b + R_BIRTH_MASS], add_mass = P[P_ADD_MASS_FACTOR] * BUPS[b + R_SIZE] * BUPS[b + R_SIZE], rate = BUPS[b + R_MUTATOR], donor = BUPS[b + R_DONOR];
	int reach = int(BUPS[b + R_REACH] + 0.5);  // (the building size from the size gene; the mutation rate of this bup, which its daughter is made at)
	float room = max(0.0, float(n_now) + float(DS(d, DS_GROWTH)) - float(DPU(d, DP_LIMIT)));  // (what to take from the dish this step)
	float trim = room / float(n_now);
	if (room > 0.0 && DPU(d, DP_NEARBY) == 1u && n_now < 65536u) {  // (one neighbourhood: `take` bups go, neither more nor fewer; a limit cut under more bups than that, whose product below would not fit 32 bits, takes them by chance)
		uint take = min(n_now + DS(d, DS_GROWTH) - DPU(d, DP_LIMIT), n_now - 1u);  // (never the last bup)
		uint from = DISH_STREAM(d, 0u, 778U) % n_now;  // (the same for the whole dish in this step)
		trim = (l * take + from) % n_now + take >= n_now ? 2.0 : 0.0;  // (2, above every draw, for `take` of the dish's bups, spread evenly over its slots, each as likely)
	} else if (room > 0.0 && DS(d, DS_NEARBY_SUM) != 0u) {
		float over = max(0.0, float(n_now) - float(DPU(d, DP_LIMIT)));  // (what is over the limit now is taken evenly, the rest near the growth)
		trim = (over + (room - over) * nearby_local(d, BUPS[b + R_X], BUPS[b + R_Y])) / float(n_now);
	}
	bool natural;
	if (FLAG(d, DPF_STATIONARY)) {  // the stationary phase: a starving bup (at the growth floor) dies at a constant rate that grows with its metabolism and the square of its speed, or when it has shrunk to a share of its birth mass
		natural = u01(s) < P[P_DEATH_CHANCE];
		if (!natural && energy <= P[P_FLOOR_PER_MASS] * mass) natural = mass < P[P_STARVE_MIN_MASS_SHARE] * birth || u01(s) < 1.0 - exp(-P[P_STARVE_DEATH_RATE] * (P[P_STARVE_STILL] + P[P_STARVE_SWIM] * BUPS[b + R_SPEED] * BUPS[b + R_SPEED]) * exp(P[P_STARVE_DEATH_EXPONENT] * BUPS[b + R_METABOLISM]) * P[P_DELTA]);
	} else {
		natural = energy <= 0.0 || u01(s) < P[P_DEATH_CHANCE];
	}
	bool trimmed = !natural && u01(s) < trim;  // (the same draws as one chain of `||`)
	if (trimmed) atomicAdd(DS(d, DS_TRIMMED), 1u);  // (counted, so that the growth the next trim expects leaves out the trim's own deaths)
	if (natural) BUPS[b + R_PY] = -2.0;  // (a death by starvation or chance, not a trim: `pool_death_clouds` gives its body back; the record is gone after `pool_compact`)
	if (natural || trimmed) {
		LEDGER(d, LG_LIFE, energy + P[P_COST_PER_MASS] * mass - (natural && P[P_DEATH_GIVE] > 0.0 ? P[P_DEATH_GIVE] * mass : 0.0))
		return;
	}
	SURV[i] = 1u;
	if (mass >= birth + add_mass) {
		float keep = clamp(0.5 + P[P_DIVISION_SPREAD] * gauss(s), 0.35, 0.65);
		float dm = mass * (1.0 - keep), de = energy * (1.0 - keep);
		mass *= keep; energy *= keep;
		BUPS[b + R_MASS] = mass; BUPS[b + R_ENERGY] = energy; BUPS[b + R_BIRTH_MASS] = mass;
		BUPS[b + R_DIVISIONS] += 1.0;  // (the cell left in the parent's place is a product of this division, whether or not the daughter lives)
		BUPS[b + R_GENERATION] += 1.0; atomicMax(DS(d, DS_GENERATION), uint(BUPS[b + R_GENERATION]));  // (the line's divisions since it entered this dish, and the dish's most)
		// the daughter's genome: the parent's, mutated
		float g[4] = float[4](BUPS[b + R_SPEED], BUPS[b + R_SENSE], BUPS[b + R_METABOLISM], BUPS[b + R_SIZE]);
		float hue = BUPS[b + R_HUE], sat = BUPS[b + R_SAT], val = BUPS[b + R_VAL], harm = BUPS[b + R_HARM], muts = BUPS[b + R_MUTATIONS];
		bool lethal = false;
		int traits = poisson(P[P_TRAIT_MUTATIONS] * rate, s);
		for (int t = 0; t < traits; t++) {
			int gene = int(u01(s) * 4.0) % 4;
			int lv = (reach >> (2 * gene)) & 3;
			float changed = clamp(g[gene] + gauss(s) * P[P_GENE_STEP + gene], P[P_GENE_MIN + gene], P[P_GENE_MAX + gene] * (lv == 0 ? 1.0 : (lv == 1 ? P[P_REACH_FACTOR_1] : (lv == 2 ? P[P_REACH_FACTOR_2] : P[P_REACH_FACTOR_3]))));
			if (changed != g[gene]) {
				g[gene] = changed; muts += 1.0;
				drift(hue, sat, val, s);
			}
		}
		int harmful = poisson(P[P_HARMFUL_MUTATIONS] * rate, s);
		for (int t = 0; t < harmful; t++) {
			if (u01(s) < P[P_LETHAL_FRACTION]) lethal = true;
			else harm = min(harm + gamma_(P[P_HARM_SHAPE], s) * P[P_MEAN_HARM] / P[P_HARM_SHAPE], P[P_MAX_HARM]);
			muts += 1.0;
			drift(hue, sat, val, s);
		}
		if (harm > 0.0) {
			int repairs = poisson(P[P_COMPENSATORY_MUTATIONS] * rate, s);
			for (int t = 0; t < repairs; t++) {
				harm = max(harm + log(max(u01(s), 1e-12)) * P[P_MEAN_REPAIR], 0.0);
				muts += 1.0;
				drift(hue, sat, val, s);
			}
		}
		// The mutation rate itself changes in jumps: a new mutator allele sets it to one of three folds, an antimutator halves it.
		float mutator = rate, allele = u01(s);
		if (allele < P[P_MUTATOR_RATE]) {
			float pick = u01(s);
			mutator = max(mutator, pick < 0.2 ? P[P_MUTATOR_FOLD_WEAK] : (pick < 0.8 ? P[P_MUTATOR_FOLD_STRONG] : P[P_MUTATOR_FOLD_TOP]));
			muts += 1.0; drift(hue, sat, val, s);
		} else if (mutator > 1.0 && allele < P[P_MUTATOR_RATE] * (1.0 + P[P_MUTATOR_DOWN_SHARE])) {
			mutator = max(1.0, mutator * 0.5);
			muts += 1.0; drift(hue, sat, val, s);
		}
		float flip = u01(s);  // (the F factor integrates or leaves, rarely)
		float child_donor = donor > 0.5 ? (flip < P[P_DONOR_LOSS] ? 0.0 : 1.0) : (flip < P[P_DONOR_GAIN] ? 1.0 : 0.0);
		int child_reach = reach;  // (a rare mutation raises one gene's ceiling, up to three times)
		int key_now = (child_reach >> 8) & 3;  // (the acetate key: potentiated at a rate, then made by a potentiated line at another; a mutator multiplies both, and the ceilings' rate)
		if (key_now == 0 ? u01(s) < rate * P[P_KEY_POTENTIATION_RATE] : (key_now == 1 && u01(s) < rate * P[P_KEY_RATE])) { child_reach += 256; muts += 1.0; drift(hue, sat, val, s); }
		if (u01(s) < rate * P[P_REACH_RATE]) {
			int gg = int(u01(s) * 4.0) % 4;
			if (((child_reach >> (2 * gg)) & 3) < 3) { child_reach += 1 << (2 * gg); muts += 1.0; drift(hue, sat, val, s); }
		}
		LEDGER(d, LG_LIFE, lethal ? de + P[P_COST_PER_MASS] * dm : de - min(de, P[P_RESERVE_PER_MASS] * dm))
		if (!lethal) {
			KID[i] = 1u;
			float a = u01(s) * 6.2831853, off = 0.5 * mass * P[P_MASS_UM];
			uint c = i * RECORD_WORDS;
			CHILD[c + R_ID_LO] = 0.0;  // (the id, R_ID_LO and R_ID_HI, is written by `pool_compact` as integers)
			CHILD[c + R_X] = BUPS[b + R_X] + cos(a) * off; CHILD[c + R_Y] = BUPS[b + R_Y] + sin(a) * off;
			CHILD[c + R_DX] = 1.0; CHILD[c + R_DY] = 0.0;
			CHILD[c + R_ENERGY] = min(de, P[P_RESERVE_PER_MASS] * dm); CHILD[c + R_MASS] = dm; CHILD[c + R_BIRTH_MASS] = dm;
			CHILD[c + R_SPEED] = g[0]; CHILD[c + R_SENSE] = g[1]; CHILD[c + R_METABOLISM] = g[2]; CHILD[c + R_SIZE] = g[3];
			CHILD[c + R_REACH] = float(child_reach);
			CHILD[c + R_MUTATOR] = mutator;
			CHILD[c + R_DONOR] = child_donor;
			CHILD[c + R_HARM] = harm;
			CHILD[c + R_HUE] = hue; CHILD[c + R_SAT] = sat; CHILD[c + R_VAL] = val; CHILD[c + R_MUTATIONS] = muts; CHILD[c + R_DIVISIONS] = BUPS[b + R_DIVISIONS]; CHILD[c + R_GENERATION] = BUPS[b + R_GENERATION]; CHILD[c + 29u] = 0.0; CHILD[c + 30u] = 0.0; CHILD[c + 31u] = 0.0;  // (the spare words, zeroed so a newborn never carries another bup's)
			CHILD[c + R_ID_HI] = 0.0; CHILD[c + R_PX] = 3e38; CHILD[c + R_PY] = 3e38;  // (no picture yet: no trail)
			CHILD[c + R_FAST] = -1.0; CHILD[c + R_SLOW] = 0.0; CHILD[c + R_NOISE] = 0.0; CHILD[c + R_TUMBLING] = 0.0;  // (no chemotaxis memory yet: a fast signal below 0 is none read)
		}
	}
}
