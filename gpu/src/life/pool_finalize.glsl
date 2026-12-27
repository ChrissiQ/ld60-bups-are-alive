// Each dish's counts after the bups' life and the scans, and the next layout (one group of 256 threads, POOL_ROWS_PER_THREAD rows each): for a
// running row its kept bups and newborns (from the scans at its first and last slot), the count after the step (up to DP_CAP), what the trim expects
// of the next step (its growth is the room the trim takes near where the bups grow: `include/life.glsl`), its births and deaths; every row's sum of its
// neighbourhoods' growth, which the step's trim has used, back to 0; then over every row in row order the next layout's starts (segments of whole blocks) and the event ring's
// places of each dish's births and deaths this step (after every event of the iteration so far: the sum of DS_BIRTHS and DS_DEATHS over the rows),
// and the next layout's slots in use.
#pragma buffers SURV KID EXCS EXCK DSTATE DISHP DNEXT
layout(local_size_x = 256) in;
#include "include/pool.glsl"
#include "include/dish_next.glsl"
#include "include/flag.glsl"

const float CAP_SIGMAS = 4.0;
const uint CAP_LIMIT_PARTS = 16u;  // (the margin is at most the limit over this)
shared uint sh_size[256], sh_births[256], sh_deaths[256], sh_tb[256], sh_td[256];
void main() {
	if (gl_WorkGroupID.x != 0u) return;
	uint t = gl_LocalInvocationID.x;
	uint size[POOL_ROWS_PER_THREAD], births[POOL_ROWS_PER_THREAD], deaths[POOL_ROWS_PER_THREAD];
	uint my_size = 0u, my_births = 0u, my_deaths = 0u, tb = 0u, td = 0u;
	for (uint r = 0u; r < POOL_ROWS_PER_THREAD; r++) {
		uint d = t * POOL_ROWS_PER_THREAD + r;
		size[r] = 0u; births[r] = 0u; deaths[r] = 0u;
		tb += DS(d, DS_BIRTHS); td += DS(d, DS_DEATHS);
		DS(d, DS_NEARBY_SUM) = 0u;
		if (!FLAG(d, DPF_RUNNING)) continue;
		uint n = DS(d, DS_COUNT), start = DS(d, DS_START);
		uint surv = 0u, kids = 0u;
		if (n > 0u) {
			uint last = start + n - 1u;
			DN(d, DN_SURV_BASE) = EXCS[start]; DN(d, DN_KID_BASE) = EXCK[start];
			surv = EXCS[last] + SURV[last] - EXCS[start];
			kids = EXCK[last] + KID[last] - EXCK[start];
		}
		uint next = min(surv + kids, DPU(d, DP_CAP));
		DS(d, DS_SURVIVORS) = surv; DS(d, DS_NEWBORN) = kids; DS(d, DS_NEXT_COUNT) = next;
		int natural = int(n - surv) - int(DS(d, DS_TRIMMED));
		int growth = int(kids) - natural;
		float margin = CAP_SIGMAS * sqrt(2.0 * float(kids + uint(max(natural, 0))));
		DS(d, DS_GROWTH) = uint(max(growth, 0)) + min(uint(ceil(margin)), DPU(d, DP_LIMIT) / CAP_LIMIT_PARTS);
		births[r] = next - surv; deaths[r] = n - surv;
		DS(d, DS_TRIMMED) = 0u;
		size[r] = (next + BLK_SLOTS - 1u) & ~(BLK_SLOTS - 1u);
		my_size += size[r]; my_births += births[r]; my_deaths += deaths[r];
	}
	sh_size[t] = my_size; sh_births[t] = my_births; sh_deaths[t] = my_deaths; sh_tb[t] = tb; sh_td[t] = td;
	barrier();
	for (uint off = 1u; off < 256u; off <<= 1u) {
		uint a = t >= off ? sh_size[t - off] : 0u, bb = t >= off ? sh_births[t - off] : 0u, c = t >= off ? sh_deaths[t - off] : 0u;
		uint e = t >= off ? sh_tb[t - off] : 0u, f = t >= off ? sh_td[t - off] : 0u;
		barrier();
		sh_size[t] += a; sh_births[t] += bb; sh_deaths[t] += c; sh_tb[t] += e; sh_td[t] += f;
		barrier();
	}
	uint at = sh_size[t] - my_size, bat = sh_tb[255] + sh_births[t] - my_births, dat = sh_td[255] + sh_deaths[t] - my_deaths;
	for (uint r = 0u; r < POOL_ROWS_PER_THREAD; r++) {
		uint d = t * POOL_ROWS_PER_THREAD + r;
		DN(d, DN_START) = at; DN(d, DN_SIZE) = size[r]; DN(d, DN_BIRTH_BASE) = bat; DN(d, DN_DEATH_BASE) = dat;
		at += size[r]; bat += births[r]; dat += deaths[r];
		if (FLAG(d, DPF_RUNNING)) { DS(d, DS_BIRTHS) += births[r]; DS(d, DS_DEATHS) += deaths[r]; }
	}
	if (t == 255u) DNEXT[DN_TOTAL_WORD] = sh_size[255];
}
