// The clouds of dish row `pcs.pa`, every one, for the picture alone (no list is read): each adds its concentration at the centres of the grid squares
// its reach covers (a cloud with no reach, which no bup can sense and no list holds, the block of grid squares round it), into a sum a cell of the
// dish (FAINTLO, FAINTHI: fixed point, FAINT_UNIT x 2^30 to the unit of concentration, wide enough for a strong cloud and fine to well under the
// detection floor, so the order the threads run in does not matter). A cloud made since the lists were last built (its sigma word is still 0) is not
// yet in the picture.
#pragma buffers WORLD DISHP PUFF PDLO PDHI PSCALE INSIDE FAINTLO FAINTHI
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"

// an amount (at most 2^34 FAINT_UNIT) added to a sum in fixed point whole: the part over 4 to the high word, the rest to the low
#define ADD_FIXED_WIDE(LO, HI, cell, amount) { float a_ = amount; float h_ = floor(a_ * 0.25); float r_ = a_ - h_ * 4.0; if (h_ > 0.0) atomicAdd(HI[cell], uint(h_)); ADD64(LO, HI, cell, uint(r_ * 1073741824.0)) }
void f(uint k) {
	uint o = k * 8u, d = uint(pcs.pa);
	if (PUFF[o + 5] < 0.5 || floatBitsToUint(PUFF[o + 5]) - PUFF_ROW_BASE != d) return;
	if (PUFF[o + 7] <= 0.0) return;  // (not yet looked at by the lists)
	// the mass the cloud had when the step's lists were built: what the commit took off it is put back
	float dm = FIX20(PDHI[k], PDLO[k]);
	float x = PUFF[o], y = PUFF[o + 1], mass = PUFF[o + 2] + (dm > 0.0 ? dm * PSCALE[k] : 0.0), v = PUFF[o + 3];
	if (!(mass > 0.0) || !(v > 0.0)) return;
	int n = int(DPU(d, DP_SQUARES)); float sp = DPF(d, DP_SPACING), org = DPF(d, DP_RADIUS); uint base = DPU(d, DP_FIELD_BASE);
	float reach = PUFF[o + 6] > 0.0 ? sqrt(PUFF[o + 6]) : 0.0;
	int x0 = max(0, int(floor((x - reach + org) / sp - 0.5))), x1 = min(n - 1, int(ceil((x + reach + org) / sp - 0.5)));
	int y0 = max(0, int(floor((y - reach + org) / sp - 0.5))), y1 = min(n - 1, int(ceil((y + reach + org) / sp - 0.5)));
	for (int cy = y0; cy <= y1; cy++) for (int cx = x0; cx <= x1; cx++) {
		uint l = uint(cy * n + cx);
		if (INSIDE[base + l] == 0) continue;
		float dx = (float(cx) + 0.5) * sp - org - x, dy = (float(cy) + 0.5) * sp - org - y;
		float c = mass / (6.2831853 * v) * exp(-(dx * dx + dy * dy) * 0.5 / v) * FAINT_UNIT;
		ADD_FIXED_WIDE(FAINTLO, FAINTHI, l, c)
	}
}
GRID_LOOP(f, WORLD[WD_CLOUD_SLOTS])
