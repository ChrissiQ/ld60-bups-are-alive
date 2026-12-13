// The events of step pcs.pa, one thread so that the slots are taken in the events' order (dish by dish). A cloud takes the next slot of the pool and
// of its dish's counter; one past its dish's quota goes onto the grid, and one that the pool's physical slots cannot hold goes onto the grid too and
// raises the overflow flag (the host sizes the slots so that it does not happen; when it does, the dish's run is no longer its run alone, and the
// flag stays). A plankton husk takes the next husk slot; past the dish's husk quota, or past the pool's husk slots (the overflow flag), its energy is
// given back at once, as a death's is (a cloud of variance 100, or onto the grid where the dish does not accept one).
#pragma buffers WORLD DSTATE DISHP PUFF EVR EVP CONC INSIDE HUSK
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/accepts.glsl"

uint slots_g, cap_g;
// a point's nutrient onto the four squares about it at once: one thread adds, in the events' order
void deposit_now_d(uint d, float x, float y, float mass) {
	int n = int(DPU(d, DP_SQUARES)); float sp = DPF(d, DP_SPACING), org = DPF(d, DP_RADIUS); uint base = DPU(d, DP_FIELD_BASE); float area = sp * sp;
	float fx = (x + org) / sp - 0.5, fy = (y + org) / sp - 0.5;
	int bx = int(floor(fx)), by = int(floor(fy));
	float tx = fx - float(bx), ty = fy - float(by);
	uint squares[4]; float weights[4]; float kept = 0.0; int count = 0;
	for (int k = 0; k < 4; k++) {
		int cx = bx + (k & 1), cy = by + (k >> 1);
		if (cx < 0 || cy < 0 || cx >= n || cy >= n || INSIDE[base + uint(cy * n + cx)] == 0) continue;
		float w = ((k & 1) != 0 ? tx : 1.0 - tx) * ((k >> 1) != 0 ? ty : 1.0 - ty);
		squares[count] = base + uint(cy * n + cx); weights[count] = w; kept += w; count++;
	}
	if (count == 0) return;
	if (kept <= 1e-9) { CONC[squares[0]] += mass / area; return; }
	for (int k = 0; k < count; k++) CONC[squares[k]] += mass * weights[k] / kept / area;
}
void to_grid_d(uint d, float x, float y, float mass, float v) {
	int n = int(DPU(d, DP_SQUARES)); float sp = DPF(d, DP_SPACING), org = DPF(d, DP_RADIUS); uint base = DPU(d, DP_FIELD_BASE); float area = sp * sp; float reach = 4.0 * sqrt(v);
	int x0 = max(0, int(floor((x - reach + org) / sp - 0.5))), x1 = min(n - 1, int(ceil((x + reach + org) / sp - 0.5)));
	int y0 = max(0, int(floor((y - reach + org) / sp - 0.5))), y1 = min(n - 1, int(ceil((y + reach + org) / sp - 0.5)));
	float sum = 0.0;
	for (int cy = y0; cy <= y1; cy++) for (int cx = x0; cx <= x1; cx++) {
		if (INSIDE[base + uint(cy * n + cx)] == 0) continue;
		float dx = (float(cx) + 0.5) * sp - org - x, dy = (float(cy) + 0.5) * sp - org - y;
		sum += exp(-(dx * dx + dy * dy) / (2.0 * v));
	}
	if (sum > 1e-12) {
		for (int cy = y0; cy <= y1; cy++) for (int cx = x0; cx <= x1; cx++) {
			if (INSIDE[base + uint(cy * n + cx)] == 0) continue;
			float dx = (float(cx) + 0.5) * sp - org - x, dy = (float(cy) + 0.5) * sp - org - y;
			CONC[base + uint(cy * n + cx)] += mass * exp(-(dx * dx + dy * dy) / (2.0 * v)) / sum / area;
		}
		return;
	}
	deposit_now_d(d, x, y, mass);
}
void put_cloud(uint d, float x, float y, float mass, float v, float cut) {
	uint q = DS(d, DS_CLOUD_SLOTS);
	if (q >= DPU(d, DP_CLOUD_QUOTA)) { to_grid_d(d, x, y, mass, v); DS(d, DS_CLOUDS_TO_GRID) += 1u; return; }
	if (slots_g >= cap_g) { WORLD[WD_OVERFLOW] = 1u; DS(d, DS_OVERFLOW) = 1u; to_grid_d(d, x, y, mass, v); return; }
	uint o = slots_g * 8u;
	PUFF[o] = x; PUFF[o + 1] = y; PUFF[o + 2] = mass; PUFF[o + 3] = v; PUFF[o + 4] = cut;
	PUFF[o + 5] = uintBitsToFloat(PUFF_ROW_BASE + d); PUFF[o + 6] = 0.0; PUFF[o + 7] = 0.0;
	slots_g++; DS(d, DS_CLOUD_SLOTS) = q + 1u;
}
void main() {
	if (gl_GlobalInvocationID.x != 0u) return;  // (one thread: a dispatch of 1 runs a whole group of 64)
	int st = int(pcs.pa);
	int start = EVR[st * 4], cnt = EVR[st * 4 + 1];
	slots_g = WORLD[WD_CLOUD_SLOTS]; cap_g = WORLD[WD_PUFF_CAPACITY];
	uint husk_cap = WORLD[WD_HUSK_CAPACITY];
	for (int e = 0; e < cnt; e++) {
		uint q = uint(start + e) * EV_PUFF_FLOATS;
		uint d = floatBitsToUint(EVP[q + 5]) - PUFF_ROW_BASE;
		if (EVP[q + 4] < 0.0) {  // a plankton husk
			uint hv = DS(d, DS_HUSKS), hs = WORLD[WD_HUSK_SLOTS];
			bool quota_full = hv >= DPU(d, DP_HUSK_QUOTA);
			if (quota_full || hs >= husk_cap) {  // (a cloud of variance 100, or onto the grid)
				if (!quota_full) { WORLD[WD_OVERFLOW] = 1u; DS(d, DS_OVERFLOW) = 1u; }
				if (accepts_d(d, EVP[q], EVP[q + 1]) && 10.0 < DPF(d, DP_HANDOVER)) put_cloud(d, EVP[q], EVP[q + 1], EVP[q + 2], 100.0, 1.0);
				else deposit_now_d(d, EVP[q], EVP[q + 1], EVP[q + 2]);
				continue;
			}
			uint o = hs * 8u;
			HUSK[o] = EVP[q]; HUSK[o + 1] = EVP[q + 1]; HUSK[o + 2] = EVP[q + 2]; HUSK[o + 3] = 0.0; HUSK[o + 4] = 0.0;
			HUSK[o + 5] = uintBitsToFloat(PUFF_ROW_BASE + d); HUSK[o + 6] = 1.0; HUSK[o + 7] = 0.0;
			WORLD[WD_HUSK_SLOTS] = hs + 1u; DS(d, DS_HUSKS) = hv + 1u;
			continue;
		}
		put_cloud(d, EVP[q], EVP[q + 1], EVP[q + 2], EVP[q + 3], EVP[q + 4]);
	}
	WORLD[WD_CLOUD_SLOTS] = slots_g;
}
