// The tracked bups' records (`include/track.glsl`).
#pragma buffers DSTATE BUPS_U TQ TR
layout(local_size_x = 64) in;
#define BEFORE
#include "include/pool.glsl"
#include "include/track.glsl"
