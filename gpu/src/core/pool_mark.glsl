// The completion mark: WORLD's serial word becomes `pcs.pa`, a whole number below 2^24 (a float holds it exactly). It is recorded after everything
// else of a submit and before a read back is copied out, and the read back's last word is a copy of it (SimCore `_stamp`): a read back that carries
// the number tells the host that the device ran the submit to its end. One thread, no other word is touched.
#pragma buffers WORLD
layout(local_size_x = 64) in;

void main() {
	if (gl_GlobalInvocationID.x != 0u) return;
	WORLD[WD_SERIAL] = uint(pcs.pa);
}
