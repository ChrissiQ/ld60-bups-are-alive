// The acetate of each square after the bups have asked: the share it gives of what they want (SCALE2), that much less, and what they let go more.
#pragma buffers P WORLD SQUAREDISH DISHP CONC2 CONC2B AWLO AWHI ADLO ADHI SCALE2
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"

void f(uint i, uint d, uint l) {
	float dm = FIX30(AWHI[i], AWLO[i]);
	float dep = FIX30(ADHI[i], ADLO[i]);
	float sp = DPF(d, DP_SPACING);
	float area = sp * sp;
	float c = CONC2B[i];
	float s = 0.0;
	if (dm > 0.0 && c > 0.0) {
		s = min(1.0, c * area / dm);
		c = max(c - dm * s / area, 0.0);
	}
	SCALE2[i] = s;
	CONC2[i] = c + dep / area;
	AWLO[i] = 0u; AWHI[i] = 0u; ADLO[i] = 0u; ADHI[i] = 0u;
}
SQUARE_LOOP(f, WORLD[WD_SQUARES])
