// The fused field pass: the feed and the diffusion's sub-iterations of both fields in shared-memory tiles with a halo, in place of pool_feed and the
// ping-pong of pool_diffuse_a/b and pool_diffuse2_a/b (which stay, for the checks that run them alone and for `SimCore.lone_field`). Per square the
// arithmetic is the same, in the same order (the feed added to the square as the first thing the first sub-iteration reads, then left, right, up,
// down, `v + k * acc`, a square outside the dish copied); a halo square is computed again by the tiles that share it from the same words, so its
// value is the same in each. A tile is FIELD_TILE squares square and a round of m sub-iterations (at most FIELD_HALO) reads a halo of m squares round
// it and writes only the tile, so a dish takes `field_rounds(iterations)` rounds, the rounds' m adding up to its iterations (`round_steps`). A round
// reads the A buffers (CONC, CONC2) when it is even and the B buffers (EFF, CONC2B) when it is odd, and writes the other: a dish's rounds are always
// an odd number, so the diffusion always ends in B, and the kernels that follow read the acetate there (pool_apply, pool_ac_squares, which writes
// CONC2 again) and pool_dep_land puts the glucose from EFF into CONC with the deposits. A dish without acetate has its acetate copied A to B in its
// first round (acetate's kernels read B). `TILES` holds a word a tile of the dishes running, those with the most rounds first: the dish's row in the
// upper 16 bits and the tile's number in the dish in the lower; pcs.pa is the round, pcs.pb the tiles that still have a round to run.
#pragma buffers DISHP TILES INSIDE CONC EFF WGT CONC2 CONC2B
layout(local_size_x = FIELD_GROUP) in;
#include "include/pool.glsl"

#define TW int(FIELD_TILE)
#define HL int(FIELD_HALO)
#define SW (TW + 2 * HL)
#define SN (SW * SW)
shared float sg[2 * SN];
shared float sa[2 * SN];
shared uint si[SN];
void main() {
	if (gl_WorkGroupID.x >= uint(pcs.pb)) return;
	uint t = TILES[gl_WorkGroupID.x];
	uint d = t >> 16u, ti = t & 0xFFFFu;
	uint iters = DPU(d, DP_ITERATIONS);
	uint rounds = (iters + 2u) / 3u;
	if ((rounds & 1u) == 0u) rounds += 1u;
	uint r = uint(pcs.pa);
	if (r >= rounds) return;
	uint m = (iters * (r + 1u)) / rounds - (iters * r) / rounds;
	int n = int(DPU(d, DP_SQUARES));
	uint base = DPU(d, DP_FIELD_BASE);
	int tpa = (n + TW - 1) / TW;
	int x0 = (int(ti) % tpa) * TW, y0 = (int(ti) / tpa) * TW;
	float k = DPF(d, DP_K), feed = DPF(d, DP_FEED);
	bool ac = ((DPU(d, DP_FLAGS) >> DPF_ACETATE) & 1u) != 0u;
	bool odd = (r & 1u) != 0u;
	uint lid = gl_LocalInvocationID.x;
	for (uint i = lid; i < uint(SN); i += FIELD_GROUP) {
		int gx = x0 + int(i) % SW - HL, gy = y0 + int(i) / SW - HL;
		float g = 0.0, a = 0.0;
		uint s = 0u;
		if (gx >= 0 && gx < n && gy >= 0 && gy < n) {
			uint c = base + uint(gy * n + gx);
			s = uint(INSIDE[c]);
			if (odd) {
				g = EFF[c];
				if (ac) a = CONC2B[c];
			} else {
				g = CONC[c];
				if (r == 0u) g += feed * WGT[c];  // (once a step, whatever the rounds)
				if (ac) a = CONC2[c];
			}
		}
		sg[i] = g; sa[i] = a; si[i] = s;
	}
	barrier();
	uint p = 0u;
	for (uint it = 0u; it < m; it++) {
		uint so = p * uint(SN), dso = (1u - p) * uint(SN);
		for (uint i = lid; i < uint(SN); i += FIELD_GROUP) {
			int lx = int(i) % SW, ly = int(i) / SW;
			int gx = x0 + lx - HL, gy = y0 + ly - HL;
			float v = sg[so + i], va = sa[so + i];
			float ov = v, ova = va;
			if (si[i] != 0u) {
				float acc = 0.0, acca = 0.0;
				if (gx > 0 && lx > 0 && si[i - 1u] != 0u) { acc += sg[so + i - 1u] - v; acca += sa[so + i - 1u] - va; }
				if (gx < n - 1 && lx < SW - 1 && si[i + 1u] != 0u) { acc += sg[so + i + 1u] - v; acca += sa[so + i + 1u] - va; }
				if (gy > 0 && ly > 0 && si[i - uint(SW)] != 0u) { acc += sg[so + i - uint(SW)] - v; acca += sa[so + i - uint(SW)] - va; }
				if (gy < n - 1 && ly < SW - 1 && si[i + uint(SW)] != 0u) { acc += sg[so + i + uint(SW)] - v; acca += sa[so + i + uint(SW)] - va; }
				ov = v + k * acc;
				ova = va + k * acca;
			}
			sg[dso + i] = ov; sa[dso + i] = ova;
		}
		barrier();
		p = 1u - p;
	}
	for (uint o = lid; o < uint(TW * TW); o += FIELD_GROUP) {
		int gx = x0 + int(o) % TW, gy = y0 + int(o) / TW;
		if (gx < n && gy < n) {
			uint c = base + uint(gy * n + gx);
			uint i = uint(HL + int(o) / TW) * uint(SW) + uint(HL + int(o) % TW) + p * uint(SN);
			if (odd) {
				CONC[c] = sg[i];
				if (ac) CONC2[c] = sa[i];
			} else {
				EFF[c] = sg[i];
				if (ac) CONC2B[c] = sa[i];
				else CONC2B[c] = CONC2[c];
			}
		}
	}
}
