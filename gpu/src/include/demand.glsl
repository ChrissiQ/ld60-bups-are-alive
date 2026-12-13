// What a bup wants of the nutrient where it is, shared between the grid (WANT, of square SQUAREOF) and the clouds (WANTC) as it reads them there, and
// added to what is asked of the square and of each cloud that reaches it. A bup with a full reserve wants nothing. KEEP_CLOUDC, for a kernel that
// defines it, keeps what it read of the clouds in CLOUDC.

void add_fixed(uint square, float w, int which) { // what is wanted (0), what is read (1) and the own square's share of it (2), summed per square
	if (which == 0) ADD_FIXED30(DLO, DHI, square, w)
	else if (which == 1) ADD_FIXED30(RLO, RHI, square, w)
	else ADD_FIXED30(ALO, AHI, square, w)
}
void add_puff_demand(uint k, float mass) { ADD_FIXED20(PDLO, PDHI, k, mass) }
// each cloud that reaches a point (r0, r1: x, y, mass, variance | reach^2, sigma, cloud index, 0) is asked for its share of what the bup wants
#define CLOUD_BODY \
	float ddx = x - r0.x, ddy = y - r0.y, r2 = fma(ddy, ddy, ddx * ddx); \
	if (r2 <= r1.x) { \
		uint k = uint(r1.z); \
		float ci = r0.z / (6.2831853 * r0.w) * exp(-r2 * 0.5 / r0.w); \
		add_puff_demand(k, wc * ci / cc); \
	}
void demand_unlisted(uint d, float x, float y, float wc, float cc) {
	uint e1 = WORLD[WD_CLOUD_SLOTS];
	for (uint e = 0u; e < e1; e++) {
		vec4 r0, r1;
		if (!slot_entry(e, d, r0, r1)) continue;
		CLOUD_BODY
	}
}
void demand(uint i, uint d, uint l) {
	uint b = i * RECORD_WORDS;
	float x = BUPS[b + R_X], y = BUPS[b + R_Y], energy = BUPS[b + R_ENERGY], mass = BUPS[b + R_MASS], metab = BUPS[b + R_METABOLISM], yld = exp(-BUPS[b + R_HARM]) / sqrt(BUPS[b + R_METABOLISM]);
	float max_e = P[P_RESERVE_PER_MASS] * mass;
	WANT[i] = -1.0; WANTC[i] = 0.0; SQUAREOF[i] = -1;
	if (energy < max_e) {
		int o = OWNER[square_at(d, x, y)];
		float cg = 0.0, own_share = 0.0;
		if (o >= 0) readc_d(d, x, y, o, cg, own_share);
		float cc, pgx, pgy, psig; puffs_at_d(d, x, y, cc, pgx, pgy, psig);
		float ct = cg + cc;
		if (ct > 0.0) {
			float rate = P[P_UPTAKE_PER_MASS] * mass * metab;
			float room = max(max_e - energy, 0.0) / yld;
			float w = min(rate * ct / (P[P_HALF_SATURATION] + ct) * P[P_DELTA], room);
			if (w > 0.0) {
				float wg = cc > 0.0 ? w * cg / ct : w;
				float wc = w - wg;
				if (o >= 0 && CONC[o] > 0.0 && wg > 0.0) {
					WANT[i] = wg; SQUAREOF[i] = o;
					add_fixed(uint(o), wg, 0);
					add_fixed(uint(o), wg * min(cg / CONC[o], 8.0), 1);
					add_fixed(uint(o), wg * own_share, 2);
				}
				if (wc > 0.0 && cc > 0.0) {
					WANTC[i] = wc;
#ifdef KEEP_CLOUDC
					CLOUDC[i] = cc;
#endif
					uint e0, e1; bool listed = bin_list(d, x, y, e0, e1);
					if (!listed) demand_unlisted(d, x, y, wc, cc);
					else for (uint e = e0; e < e1; e++) {
						vec4 r0 = ENTD[e * 2u], r1 = ENTD[e * 2u + 1u];
						CLOUD_BODY
					}
				}
			}
		}
	}
}
