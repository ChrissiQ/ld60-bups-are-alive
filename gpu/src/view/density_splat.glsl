// density_splat: one thread a bup (bups off the picture return at once). The footprint is the least one's rod (the least length by the width, no less
// than the least width, with round ends: Bup.MIN_VISIBLE_*_PX and the body's own width), its area in pixels.
#pragma buffers P VP DEN VOUT
layout(local_size_x = 64) in;
layout(set = 0, binding = 4, rgba32i) uniform restrict readonly iimage2D PAYTEX;
layout(set = 0, binding = 5, rgba32i) uniform restrict readonly iimage2D IDTEX;
#include "include/pool.glsl"
#include "include/view.glsl"
#include "include/small.glsl"

const float PI_QUARTER = 0.7853982;
uint hash_u(uint x) {
	x ^= x >> 16u; x *= 0x7feb352du; x ^= x >> 15u; x *= 0x846ca68bu; x ^= x >> 16u;
	return x;
}
uint WIN_HASH;
void put(ivec2 at, float share, uvec3 rgb) {
	if (at.x < 0 || at.y < 0 || at.x >= int(VP[VW_DEN_W]) || at.y >= int(VP[VW_DEN_H])) return;
	float l = -log(1.0 - min(share, 0.995));
	uint wa = uint(l * float(DENSITY_ALPHA_SCALE) + 0.5);
	if (wa == 0u) return;
	uint o = (uint(at.y) * VP[VW_DEN_W] + uint(at.x)) * DENSITY_WORDS;
	atomicAdd(DEN[o + 4u], wa);
	float score = float(WIN_HASH & 0xFFFFu) * (1.0 / 65536.0) * min(share, 1.0);
	uint key = (max(uint(score * 255.0), 1u) << 24u) | (rgb.x << 16u) | (rgb.y << 8u) | rgb.z;
	atomicMax(DEN[o + 5u], key);
}
void tent(vec2 u, float area, uvec3 rgb) {
	vec2 v = u - 0.5;
	ivec2 p0 = ivec2(floor(v));
	vec2 t = v - vec2(p0);
	put(p0, area * (1.0 - t.x) * (1.0 - t.y), rgb);
	put(p0 + ivec2(1, 0), area * t.x * (1.0 - t.y), rgb);
	put(p0 + ivec2(0, 1), area * (1.0 - t.x) * t.y, rgb);
	put(p0 + ivec2(1, 1), area * t.x * t.y, rgb);
}
void f(uint k) {
	uvec4 px = payload_at(k);
	vec2 shape = unpackHalf2x16(px[PL_SHAPE]);
	if (!(shape.x > 0.0)) return;
	float pixel = vpf(VW_PIXEL);
	if (!small_at(shape.x, pixel)) {
		atomicAdd(VOUT[VO_LARGE], 1u);
		return;
	}
	vec2 u = (place_at(k, px) - vec2(vpf(VW_X0), vpf(VW_Y0))) / pixel;
	float length_px = P[P_MIN_LENGTH_PX];
	float width_px = max(P[P_WIDTH] / pixel, P[P_MIN_WIDTH_PX]);
	float area = max(length_px - width_px, 0.0) * width_px + PI_QUARTER * width_px * width_px;
	uint c = px[PL_COLOR];
	uvec3 rgb = uvec3((c >> PL_RED_SHIFT) & 255u, (c >> PL_GREEN_SHIFT) & 255u, (c >> PL_BLUE_SHIFT) & 255u);
	WIN_HASH = hash_u(k);
	tent(u, area, rgb);
}
GRID_LOOP(f, VP[VW_COUNT])
