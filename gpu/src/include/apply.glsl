// What a bup gets: the share its square (SCALE) and each cloud (PSCALE) gives of what it wanted, into its reserve; the acetate it lets go when it
// grows fast; and what it wants of the acetate where it is (WANT2, of square SQUARE2). KEEP_CLOUDC, for a kernel that defines it, takes what the bup
// read of the clouds from CLOUDC instead of reading them again.

void add_fixed2(uint square, float w, int which) { // the acetate wanted (0) and let go (1), summed per square
	if (which == 0) ADD_FIXED30(AWLO, AWHI, square, w)
	else ADD_FIXED30(ADLO, ADHI, square, w)
}
// what each cloud that reaches a point (r0, r1: x, y, mass, variance | reach^2, sigma, cloud index, 0) gives the bup, added to `got`
#define CLOUD_BODY \
	float ddx = x - r0.x, ddy = y - r0.y, r2 = fma(ddy, ddy, ddx * ddx); \
	if (r2 <= r1.x) { \
		uint k = uint(r1.z); \
		float ci = r0.z / (6.2831853 * r0.w) * exp(-r2 * 0.5 / r0.w); \
		got += wc * ci / cc * PSCALE[k]; \
	}
void apply_unlisted(uint d, float x, float y, float wc, float cc, inout float got) {
	uint e1 = WORLD[WD_CLOUD_SLOTS];
	for (uint e = 0u; e < e1; e++) {
		vec4 r0, r1;
		if (!slot_entry(e, d, r0, r1)) continue;
		CLOUD_BODY
	}
}
void apply_bup(uint i, uint d, uint l) {
	uint b = i * RECORD_WORDS;
	float wg = WANT[i], wc = WANTC[i];
	float mass = BUPS[b + R_MASS], yld = exp(-BUPS[b + R_HARM]) / sqrt(BUPS[b + R_METABOLISM]);
	float max_e = P[P_RESERVE_PER_MASS] * mass;
	float energy = BUPS[b + R_ENERGY];
	float x = BUPS[b + R_X], y = BUPS[b + R_Y];
	int o = OWNER[square_at(d, x, y)];
	WANT2[i] = 0.0;
	if (wg > 0.0 || wc > 0.0) {
		float got = wg > 0.0 ? wg * SCALE[SQUAREOF[i]] : 0.0;
		if (wc > 0.0) {
#ifdef KEEP_CLOUDC
			float cc = CLOUDC[i];
#else
			float cc, pgx, pgy, psig; puffs_at_d(d, x, y, cc, pgx, pgy, psig);
#endif

			uint e0, e1; bool listed = bin_list(d, x, y, e0, e1);
			if (!listed) apply_unlisted(d, x, y, wc, cc, got);
			else for (uint e = e0; e < e1; e++) {
				vec4 r0 = ENTD[e * 2u], r1 = ENTD[e * 2u + 1u];
				CLOUD_BODY
			}
		}
		float let_go = 0.0;
		if (got > 0.0 && mass > 0.0 && o >= 0) {
			float per_hour = got * yld / (P[P_COST_PER_MASS] * mass * P[P_DELTA]) * 3600.0;
			let_go = got * min(0.5, P[P_ACETATE_SLOPE] * max(0.0, per_hour - P[P_ACETATE_THRESHOLD]));
			if (let_go > 0.0) add_fixed2(uint(o), let_go, 1);
		}
		float before = energy;
		energy = min(energy + got * yld, max_e);
		float lost = got - (energy - before);
		LEDGER(d, LG_UPTAKE, lost)
		LEDGER(d, LG_MADE, -lost)
		LEDGER(d, LG_MADE, let_go)
	}
	float room = max_e - energy;
	if (o >= 0 && room > 0.0 && CONC2B[o] > 0.0) {
		float ca = CONC2B[o], cg = max(CONC[o], 0.0);
		float rate = P[P_ACETATE_UPTAKE] * (((int(BUPS[b + R_REACH] + 0.5) >> 8) & 3) == 2 ? P[P_KEY_FACTOR] : 1.0) * P[P_UPTAKE_PER_MASS] * mass * BUPS[b + R_METABOLISM];
		float w2 = min(rate * ca / (P[P_HALF_SATURATION] + ca) * (P[P_HALF_SATURATION] / (P[P_HALF_SATURATION] + cg)) * P[P_DELTA], room / yld);
		if (w2 > 0.0) {
			WANT2[i] = w2; SQUARE2[i] = o;
			add_fixed2(uint(o), w2, 0);
		}
	}
	BUPS[b + R_ENERGY] = energy;
}
