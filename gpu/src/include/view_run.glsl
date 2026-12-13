// Whether texel k's bup reaches into the camera's rectangle: half the reach of its quad from its middle along either axis is half its drawn length
// (no less than the least footprint) and the pixel of margin round it, or half its drawn width and its margin if that is more. The run of texels
// group g of G takes (as the grid scan cuts them).

#include "include/small.glsl"

uint visible_at(uint k) {
	uvec4 px = payload_at(k);
	vec2 shape = unpackHalf2x16(px[PL_SHAPE]);
	if (!(shape.x > 0.0)) return 0u;
	float pixel = vpf(VW_PIXEL);
	if (VP[VW_DENSITY] != 0u && small_at(shape.x, pixel)) return 0u;
	float half_reach = 0.5 * max(max(shape.x, P[P_MIN_LENGTH_PX] * pixel), max(P[P_WIDTH], P[P_MIN_WIDTH_PX] * pixel)) + pixel;
	vec2 at = place_at(k, px);
	float x = at.x, y = at.y;
	return (x + half_reach >= vpf(VW_X0) && x - half_reach <= vpf(VW_X1) && y + half_reach >= vpf(VW_Y0) && y - half_reach <= vpf(VW_Y1)) ? 1u : 0u;
}
uvec2 run_of(uint g, uint groups) {
	uint n = VP[VW_COUNT], c = (n + groups - 1u) / groups;
	uint start = min(g * c, n);
	return uvec2(start, min(start + c, n));
}
