// Nutrient dropped on cells (EDC: pool grid squares, EDA: concentrations, `pcs.pa` of them), one thread, in order (a grid square may come twice).
#pragma buffers CONC EDC EDA
layout(local_size_x = 64) in;

void main() {
	if (gl_GlobalInvocationID.x != 0u) return;
	for (uint k = 0u; k < uint(pcs.pa); k++) CONC[uint(EDC[k])] += EDA[k];
}
