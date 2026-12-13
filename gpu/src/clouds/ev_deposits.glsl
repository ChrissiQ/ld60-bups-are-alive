// A lone dish's deposits of step `pcs.pa`, in their order: EVR's row of the step holds the first and how many, EVSQ their squares, EVSA what each
// adds to its square's concentration.
#pragma buffers P CONC EVR EVSQ EVSA
layout(local_size_x = 64) in;

void main() {
	if (gl_GlobalInvocationID.x != 0u) return;  // (one thread: a dispatch of 1 runs a whole group of 64)
	int st = int(pcs.pa);
	int start = EVR[st * 4 + 2], cnt = EVR[st * 4 + 3];
	for (int e = 0; e < cnt; e++) CONC[EVSQ[start + e]] += EVSA[start + e];
}
