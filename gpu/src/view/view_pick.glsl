// The pick (within half its drawn length plus the slack, the nearest; ties to the first in the payload's order): the least d² by atomicMin on its
// bits (they order as the floats do for d² >= 0), each texel's own kept in VPD for view_pick2; the nearest bup and the count within VW_NEAR; and the
// texels of the bups looked up by id.
#pragma buffers P VP VPD VOUT
layout(local_size_x = 64) in;
layout(set = 0, binding = 4, rgba32i) uniform restrict readonly iimage2D PAYTEX;
layout(set = 0, binding = 5, rgba32i) uniform restrict readonly iimage2D IDTEX;
#include "include/pool.glsl"
#include "include/view.glsl"

void f(uint k) {
	uvec4 px = payload_at(k);
	vec2 shape = unpackHalf2x16(px[PL_SHAPE]);
	uint bits = 0xFFFFFFFFu;
	if (shape.x > 0.0) {
		if (VP[VW_PICK] != 0u) {
			float pixel = vpf(VW_PIXEL);
			float reach = 0.5 * max(shape.x, P[P_MIN_LENGTH_PX] * pixel) + vpf(VW_SLACK);
			vec2 at = place_at(k, px);
			float dx = at.x - vpf(VW_PICK_X), dy = at.y - vpf(VW_PICK_Y);
			float d2 = dx * dx + dy * dy;
			if (d2 <= reach * reach) { bits = floatBitsToUint(d2); atomicMin(VOUT[VO_D2], bits); }
			atomicMin(VOUT[VO_NEAREST], floatBitsToUint(d2));
			float near = vpf(VW_NEAR);
			if (d2 <= near * near) atomicAdd(VOUT[VO_NEAR], 1u);
		}
		if (VP[VW_FINDS] != 0u) {
			uvec2 id = uvec2(imageLoad(IDTEX, texel_at(k)).xy);
			for (uint s = 0u; s < FINDS; s++) {
				if (id.x == VP[VW_FIND + 2u * s + IDT_LO] && id.y == VP[VW_FIND + 2u * s + IDT_HI]) VOUT[VO_FOUND + s] = k;
			}
		}
	}
	VPD[k] = bits;
}
GRID_LOOP(f, VP[VW_COUNT])
