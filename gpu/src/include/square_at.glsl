// The pool square of dish d that holds a point, a place outside the grid being taken to the nearest square (called by
// `include/demand.glsl`, `include/apply.glsl` and `include/nearby.glsl`).
uint square_at(uint d, float x, float y) {
	int n = int(DPU(d, DP_SQUARES)); float sp = DPF(d, DP_SPACING), org = DPF(d, DP_RADIUS);
	int ix = clamp(int((x + org) / sp), 0, n - 1), iy = clamp(int((y + org) / sp), 0, n - 1);
	return DPU(d, DP_FIELD_BASE) + uint(iy * n + ix);
}
