// The third kernel of a grid scan (`include/scan_chunks.glsl`): each group adds its chunk's offset. For the includer to define: DST, OFFS and COUNT.

void main() {
	uint S = (COUNT), G = gl_NumWorkGroups.x, g = gl_WorkGroupID.x;
	uint C = (S + G - 1u) / G;
	uint start = min(g * C, S), end = min(start + C, S);
	uint add = OFFS[g];
	for (uint idx = start + gl_LocalInvocationID.x; idx < end; idx += 256u) DST[idx] += add;
}
