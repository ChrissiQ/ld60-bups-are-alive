// Every running row's next layout after the move (`include/pipette.glsl`).
#pragma buffers SURV EXCS DSTATE DISHP DNEXT
layout(local_size_x = 256) in;
#include "include/pool.glsl"
#include "include/dish_next.glsl"
#include "include/flag.glsl"
#include "include/pipette.glsl"

shared uint sh_size[256];
void main() {
	if (gl_WorkGroupID.x != 0u) return;
	uint t = gl_LocalInvocationID.x, src = pip_src(), dst = pip_dst();
	uint moved = 0u, n_src = DS(src, DS_COUNT), first = DS(src, DS_START);
	if (n_src > 0u) { uint last = first + n_src - 1u; moved = EXCS[last] + SURV[last] - EXCS[first]; }
	uint size[POOL_ROWS_PER_THREAD], my_size = 0u;
	for (uint r = 0u; r < POOL_ROWS_PER_THREAD; r++) {
		uint d = t * POOL_ROWS_PER_THREAD + r;
		size[r] = 0u;
		if (!FLAG(d, DPF_RUNNING)) continue;
		uint next = DS(d, DS_COUNT);
		if (d == src) { next -= moved; DN(d, DN_SURV_BASE) = n_src > 0u ? EXCS[first] : 0u; DS(d, DS_MOVED_OUT) += moved; }
		if (d == dst) {
			next += moved; DS(d, DS_MOVED_IN) += moved;
		}
		DS(d, DS_NEXT_COUNT) = next;
		size[r] = (next + BLK_SLOTS - 1u) & ~(BLK_SLOTS - 1u);
		my_size += size[r];
	}
	sh_size[t] = my_size;
	barrier();
	for (uint off = 1u; off < 256u; off <<= 1u) {
		uint a = t >= off ? sh_size[t - off] : 0u;
		barrier();
		sh_size[t] += a;
		barrier();
	}
	uint at = sh_size[t] - my_size;
	for (uint r = 0u; r < POOL_ROWS_PER_THREAD; r++) {
		uint d = t * POOL_ROWS_PER_THREAD + r;
		DN(d, DN_START) = at; DN(d, DN_SIZE) = size[r];
		at += size[r];
	}
	if (t == 255u) DNEXT[DN_TOTAL_WORD] = sh_size[255];
}
