// The husk in that slot into the place's answer (`include/husk_near.glsl`).
#pragma buffers HUSK HNR
layout(local_size_x = 64) in;

void main() {
	if (gl_GlobalInvocationID.x != 0u) return;  // (one thread: a dispatch of 1 runs a whole group of 64)
	for (uint q = 0u; q < uint(pcs.pb); q++) {
		uint a = (uint(pcs.pc) * HUSK_QUERIES + q) * HN_WORDS, k = HNR[a + 1u];
		if (k == 0u) continue;
		for (uint w = 0u; w < 5u; w++) HNR[a + 2u + w] = floatBitsToUint(HUSK[(k - 1u) * 8u + w]);
	}
}
