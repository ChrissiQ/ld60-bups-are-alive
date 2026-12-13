// The field at a point of a dish, for a bup's demand, with the share of it that is its own square's.

// the grid's concentration a bup at the point reads (bilinear in the snapshot), and how much of it is its own square's (`own`, a pool square)
void readc_d(uint d, float x, float y, int own, out float c, out float own_share) {
	int n = int(DPU(d, DP_SQUARES)); float sp = DPF(d, DP_SPACING), org = DPF(d, DP_RADIUS);
	float fx = clamp((x + org) / sp - 0.5, 0.0, float(n) - 1.001);
	float fy = clamp((y + org) / sp - 0.5, 0.0, float(n) - 1.001);
	int x0 = int(fx), y0 = int(fy);
	float tx = fx - float(x0), ty = fy - float(y0);
	int i0 = int(DPU(d, DP_FIELD_BASE)) + y0 * n + x0;
	float c00 = EFF[i0], c10 = EFF[i0 + 1], c01 = EFF[i0 + n], c11 = EFF[i0 + n + 1];
	float top = c00 + (c10 - c00) * tx;
	float bottom = c01 + (c11 - c01) * tx;
	c = top + (bottom - top) * ty;
	own_share = 0.0;
	if (OWNER[i0] == own) own_share += (1.0 - tx) * (1.0 - ty);
	if (OWNER[i0 + 1] == own) own_share += tx * (1.0 - ty);
	if (OWNER[i0 + n] == own) own_share += (1.0 - tx) * ty;
	if (OWNER[i0 + n + 1] == own) own_share += tx * ty;
}
