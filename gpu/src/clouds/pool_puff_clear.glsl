// What the bups ask of each cloud (PDLO, PDHI) and the share it gives (PSCALE), zeroed before the demand.
#pragma buffers WORLD PDLO PDHI PSCALE
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) { PDLO[k] = 0u; PDHI[k] = 0u; PSCALE[k] = 0.0; }
GRID_LOOP(f, WORLD[WD_CLOUD_SLOTS])
