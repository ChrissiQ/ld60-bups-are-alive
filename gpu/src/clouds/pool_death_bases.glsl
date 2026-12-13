// One group of 256 threads, four dish rows a thread: each row's clouds and husks, an exclusive scan of them in shared memory (integers, so the bases
// do not depend on the order the threads run in).
#pragma buffers P DSTATE DISHP CBASE
layout(local_size_x = 256) in;
#include "include/pool.glsl"
#include "include/death.glsl"

shared uint cs[256];
shared uint hs[256];
void main() {
	if (gl_WorkGroupID.x != 0u) return;
	uint t = gl_LocalInvocationID.x;
	uint c4[4], h4[4], csum = 0u, hsum = 0u;
	for (uint j = 0u; j < 4u; j++) {
		uint d = t * 4u + j, c = 0u, h = 0u;
		if (((DPU(d, DP_FLAGS) >> DPF_RUNNING) & 1u) != 0u) {
			h = husk_room(d);
			if (P[P_DEATH_GIVE] > 0.0) c = deaths_of(d) - h;
		}
		c4[j] = c; h4[j] = h; csum += c; hsum += h;
	}
	cs[t] = csum; hs[t] = hsum;
	barrier();
	for (uint off = 1u; off < 256u; off <<= 1u) {
		uint a = t >= off ? cs[t - off] : 0u, b = t >= off ? hs[t - off] : 0u;
		barrier();
		cs[t] += a; hs[t] += b;
		barrier();
	}
	uint cloud_at = cs[t] - csum, husk_at = hs[t] - hsum;
	for (uint j = 0u; j < 4u; j++) {
		uint d = t * 4u + j;
		CBASE[d] = cloud_at; CBASE[D_MAX + 1u + d] = husk_at;
		cloud_at += c4[j]; husk_at += h4[j];
	}
	if (t == 255u) { CBASE[D_MAX] = cs[255]; CBASE[2u * D_MAX + 1u] = hs[255]; }
}
