// An exclusive prefix sum over a count read on the device (COUNT), in two levels on a fixed grid (G: `GpuKernels.scan_groups`): each of G groups of
// 256 scans a chunk of ceil(S / G) elements in tiles, carrying the tiles' sums, and keeps the chunk's sum; one group scans the G sums (pcs.pa = G);
// each group adds its chunk's offset. Integers, so the result does not depend on the order the threads run in. This is the first of the three
// kernels. For the includer to define: SRC, DST, SUMS and COUNT, an expression.

shared uint tmp[256];
void main() {
	uint S = (COUNT), G = gl_NumWorkGroups.x, g = gl_WorkGroupID.x, lid = gl_LocalInvocationID.x;
	uint C = (S + G - 1u) / G;
	uint start = min(g * C, S), end = min(start + C, S);
	uint carry = 0u;
	for (uint base = start; base < end; base += 256u) {
		uint idx = base + lid;
		uint v = idx < end ? SRC[idx] : 0u;
		tmp[lid] = v;
		barrier();
		for (uint off = 1u; off < 256u; off <<= 1u) {
			uint t = lid >= off ? tmp[lid - off] : 0u;
			barrier();
			tmp[lid] += t;
			barrier();
		}
		if (idx < end) DST[idx] = carry + tmp[lid] - v;
		uint total = tmp[255];
		barrier();
		carry += total;
	}
	if (lid == 0u) SUMS[g] = carry;
}
