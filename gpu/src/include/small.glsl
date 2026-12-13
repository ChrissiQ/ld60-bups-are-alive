// Whether a bup of a length is drawn at the least footprint, at a pixel of so many µm.

bool small_at(float length, float pixel) { return length < P[P_MIN_LENGTH_PX] * pixel; }
