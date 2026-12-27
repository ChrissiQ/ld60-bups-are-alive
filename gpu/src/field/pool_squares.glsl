// What each square gives of what its bups want: the share of it (SCALE) is the uptake over the step as the square empties (the Michaelis-Menten rate
// integrated, by bisection), not more than it holds, and it is taken off the grid. And the sum of the dish's neighbourhoods' growth, for the trim.
#pragma buffers P WORLD SQUAREDISH DISHP CONC OWNER DLO DHI RLO RHI ALO AHI SCALE DSTATE NEARBY
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"
#include "include/nearby.glsl"

float neglog1m(float x) { // -ln(1 - x)
	if (x < 0.01) return x * (1.0 + x * (0.5 + x * (0.33333333 + x * 0.25)));
	return -log(1.0 - x);
}
void share(uint i, uint d) {
	float dm = FIX30(DHI[i], DLO[i]); // what the bups there wanted
	SCALE[i] = 0.0;
	float c0 = CONC[i];
	if (dm <= 0.0 || c0 <= 0.0) return;
	float rho = FIX30(RHI[i], RLO[i]) / dm; // the concentration they read, as a share of this square's
	float al = max(FIX30(AHI[i], ALO[i]) / dm, 0.02); // and how much of what they read is this square's
	float ct = max(rho * c0, 1e-12);
	float sp = DPF(d, DP_SPACING);
	float area = sp * sp;
	float k = P[P_HALF_SATURATION];
	float y = dm * (k + ct) / (area * ct);
	float lo = 0.0, hi = min(min(dm / area, c0 * 0.999999), ct * 0.999999 / al);
	if (hi + (k / al) * neglog1m(al * hi / ct) <= y) {
		lo = hi;
	} else {
		for (int it = 0; it < 32; it++) {
			float mid = 0.5 * (lo + hi);
			if (mid + (k / al) * neglog1m(al * mid / ct) < y) lo = mid; else hi = mid;
		}
		lo = 0.5 * (lo + hi);
	}
	SCALE[i] = lo * area / dm;
	CONC[i] = c0 - lo;
}
// a square that holds a neighbourhood's words (the packed ones, on the dish's first squares, which may be rim squares) adds the growth into the dish's
// sum first (`include/nearby.glsl`); then, only an owner square holds sums (a bup's square is always its owner), so this is where they are left at zero for the next step's demand
// (a step has no separate clearing pass); a word already zero is not written
void f(uint i, uint d, uint l) {
	nearby_sum(i, d, l);
	if (OWNER[i] != int(i)) return;
	share(i, d);
	if (DLO[i] != 0u) DLO[i] = 0u;
	if (DHI[i] != 0u) DHI[i] = 0u;
	if (RLO[i] != 0u) RLO[i] = 0u;
	if (RHI[i] != 0u) RHI[i] = 0u;
	if (ALO[i] != 0u) ALO[i] = 0u;
	if (AHI[i] != 0u) AHI[i] = 0u;
}
SQUARE_LOOP(f, WORLD[WD_SQUARES])
