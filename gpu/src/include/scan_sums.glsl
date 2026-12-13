// The second kernel of a grid scan (`include/scan_chunks.glsl`): one group scans the chunks' sums. For the includer to define: SUMS and OFFS.

shared uint tmp[256];
void main() {
	if (gl_WorkGroupID.x != 0u) return;
	uint G = uint(pcs.pa), lid = gl_LocalInvocationID.x;
	uint carry = 0u;
	for (uint base = 0u; base < G; base += 256u) {
		uint idx = base + lid;
		uint v = idx < G ? SUMS[idx] : 0u;
		tmp[lid] = v;
		barrier();
		for (uint off = 1u; off < 256u; off <<= 1u) {
			uint t = lid >= off ? tmp[lid - off] : 0u;
			barrier();
			tmp[lid] += t;
			barrier();
		}
		if (idx < G) OFFS[idx] = carry + tmp[lid] - v;
		uint total = tmp[255];
		barrier();
		carry += total;
	}
}
