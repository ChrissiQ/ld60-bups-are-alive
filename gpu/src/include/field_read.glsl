// The field at a point of a dish, with its gradient, for the swimmers and the probes.
// A dish's squares are one run of the pool's field buffers: its square `l` (row-major in its grid) is the square `DP_FIELD_BASE + l`, and OWNER,
// SQUAREOF, SQUARE2 and the cloud lists hold pool squares, never a dish's own index. The pool's squares in use (the bound of the square kernels) are
// WORLD[WD_SQUARES]; a dish's own geometry is in DISHP. The motion table, and every constant of the model, stay in P; no pooled kernel reads P's
// slots of a dish (squares, spacing, origin, radius, feed, handover, the bins, the capacities).

// the field's concentration at a point of dish d (bilinear in the snapshot) and its gradient: EFF4 holds each square's concentration and its
// central difference in x and y (pool_grad: divided by the true distance, one-sided at the grid's edge and where a neighbour has no owner,
// so the wall gives no gradient), so the read is four vector taps of the quad's four squares blended by the bilinear weights; the gradient
// is continuous wherever the field is and steps on no square-centre line
void readf_d(uint d, float x, float y, out float c, out float gx, out float gy) {
	int n = int(DPU(d, DP_SQUARES));
	float sp = DPF(d, DP_SPACING), org = DPF(d, DP_RADIUS);
	float fx = clamp((x + org) / sp - 0.5, 0.0, float(n) - 1.001);
	float fy = clamp((y + org) / sp - 0.5, 0.0, float(n) - 1.001);
	int x0 = int(fx), y0 = int(fy);
	float tx = fx - float(x0), ty = fy - float(y0);
	int i0 = int(DPU(d, DP_FIELD_BASE)) + y0 * n + x0;
	vec4 v00 = EFF4[i0], v10 = EFF4[i0 + 1], v01 = EFF4[i0 + n], v11 = EFF4[i0 + n + 1];
	float top = v00.x + (v10.x - v00.x) * tx;
	float bottom = v01.x + (v11.x - v01.x) * tx;
	c = top + (bottom - top) * ty;
	float gtop = v00.y + (v10.y - v00.y) * tx, gbot = v01.y + (v11.y - v01.y) * tx;
	float gleft = v00.z + (v01.z - v00.z) * ty, gright = v10.z + (v11.z - v10.z) * ty;
	gx = gtop + (gbot - gtop) * ty;
	gy = gleft + (gright - gleft) * tx;
}
// the pool square of dish d that holds a point
uint square_at(uint d, float x, float y) {
	int n = int(DPU(d, DP_SQUARES)); float sp = DPF(d, DP_SPACING), org = DPF(d, DP_RADIUS);
	int ix = clamp(int((x + org) / sp), 0, n - 1), iy = clamp(int((y + org) / sp), 0, n - 1);
	return DPU(d, DP_FIELD_BASE) + uint(iy * n + ix);
}
