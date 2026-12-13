// The motion table (TABLE, its axes and sizes in P's motion_* slots) at a slope `s` and a noise `eps`: the share of its speed a bup drifts up the
// slope with, and its spread along the slope and across it.

void lookup(float s, float eps, out float f, out float along, out float across) {
	int ns = int(P[P_MOTION_NS]), ne = int(P[P_MOTION_NE]);
	float below = 1.0;
	if (s < P[P_MOTION_S0]) { below = s / P[P_MOTION_S0]; s = P[P_MOTION_S0]; }
	float x = clamp((log(s) - P[P_MOTION_LS0]) / P[P_MOTION_DLS], 0.0, float(ns - 1) - 1e-4);
	float y = clamp((log(max(eps, 1e-12)) - P[P_MOTION_LE0]) / P[P_MOTION_DLE], 0.0, float(ne - 1) - 1e-4);
	int i = int(x), j = int(y);
	float tx = x - float(i), ty = y - float(j);
	int k00 = i * ne + j, k10 = k00 + ne, k01 = k00 + 1, k11 = k10 + 1;
	float w00 = (1.0 - tx) * (1.0 - ty), w10 = tx * (1.0 - ty), w01 = (1.0 - tx) * ty, w11 = tx * ty;
	int o1 = ns * ne, o2 = 2 * ns * ne, o3 = 3 * ns * ne;
	f = below * (TABLE[k00] * w00 + TABLE[k10] * w10 + TABLE[k01] * w01 + TABLE[k11] * w11);
	along = TABLE[o1 + k00] * w00 + TABLE[o1 + k10] * w10 + TABLE[o1 + k01] * w01 + TABLE[o1 + k11] * w11;
	across = TABLE[o2 + k00] * w00 + TABLE[o2 + k10] * w10 + TABLE[o2 + k01] * w01 + TABLE[o2 + k11] * w11;
	if (below < 1.0) {
		float flatd = TABLE[o3 + j] * (1.0 - ty) + TABLE[o3 + j + 1] * ty;
		along = flatd + (along - flatd) * below;
		across = flatd + (across - flatd) * below;
	}
}
