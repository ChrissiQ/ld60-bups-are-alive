// The field as the bups read it this step (EFF): each square the concentration of the square that owns it, 0 where none does.
#pragma buffers P WORLD SQUAREDISH DISHP CONC OWNER EFF
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint c, uint d, uint l) { int o = OWNER[c]; EFF[c] = o >= 0 ? CONC[o] : 0.0; }
SQUARE_LOOP(f, WORLD[WD_SQUARES])
