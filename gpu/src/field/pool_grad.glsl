// The snapshot with its gradient, packed into EFF4 (a vec4 a square: concentration, the central difference in x, the one in y) for the swimmers' and
// the probes' reads. The gradient is the central differences done once per square instead of once per read, divided by the true distance between the
// squares it takes. Done once per read (twelve reads of EFF instead of four) it made gate C's step a fifth longer and held gate E below x10,000;
// packed here it costs gate C 0.7% of its speed and gate E none [measured] (Apple Silicon, Metal). A neighbour counts only if it is in the grid and
// has an owner (OWNER >= 0); otherwise the square itself stands in, making the difference one-sided. So at the grid's edge, and at a rim square
// (which holds its nearest inside square's value) whose outer neighbour has no owner (the snapshot's 0), the wall gives no gradient: no nutrient
// crosses it. A square with no owner has none either. A square outside a dish's grid keeps no packed value; no read reaches there.
#pragma buffers P WORLD SQUAREDISH DISHP EFF OWNER EFF4
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint c, uint d, uint l) {
	if (OWNER[c] < 0) { EFF4[c] = vec4(0.0); return; }
	int n = int(DPU(d, DP_SQUARES));
	int x = int(l) % n, y = int(l) / n;
	float sp = DPF(d, DP_SPACING);
	int xm = x > 0 && OWNER[c - 1u] >= 0 ? x - 1 : x;
	int xp = x < n - 1 && OWNER[c + 1u] >= 0 ? x + 1 : x;
	int ym = y > 0 && OWNER[c - uint(n)] >= 0 ? y - 1 : y;
	int yp = y < n - 1 && OWNER[c + uint(n)] >= 0 ? y + 1 : y;
	float gx = xp > xm ? (EFF[c + uint(xp - x)] - EFF[c - uint(x - xm)]) / (float(xp - xm) * sp) : 0.0;
	float gy = yp > ym ? (EFF[c + uint((yp - y) * n)] - EFF[c - uint((y - ym) * n)]) / (float(yp - ym) * sp) : 0.0;
	EFF4[c] = vec4(EFF[c], gx, gy, 0.0);
}
SQUARE_LOOP(f, WORLD[WD_SQUARES])
