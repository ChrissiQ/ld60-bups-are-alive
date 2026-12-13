// The visible bups as instances of the MultiMesh (INST), in the payload's order.
#pragma buffers P VP VOFFS INST
layout(local_size_x = 256) in;
layout(set = 0, binding = 4, rgba32i) uniform restrict readonly iimage2D PAYTEX;
layout(set = 0, binding = 5, rgba32i) uniform restrict readonly iimage2D IDTEX;
#include "include/view.glsl"
#include "include/view_run.glsl"

shared uint tmp[256];
void put(uint k, uint j) {
	uvec4 px = payload_at(k);
	vec2 shape = unpackHalf2x16(px[PL_SHAPE]);
	float pixel = vpf(VW_PIXEL);
	float len = max(shape.x, P[P_MIN_LENGTH_PX] * pixel);
	float width = max(P[P_WIDTH], P[P_MIN_WIDTH_PX] * pixel);
	float margin = pixel;
	float ux = cos(shape.y), uy = sin(shape.y);
	float ql = len + 2.0 * margin, qw = width + 2.0 * margin;
	uint c = px[PL_COLOR];
	vec2 at = place_at(k, px);
	INST[j * 4u] = vec4(ux * ql, -uy * qw, 0.0, at.x);
	INST[j * 4u + 1u] = vec4(uy * ql, ux * qw, 0.0, at.y);
	INST[j * 4u + 2u] = vec4(vec3(float((c >> PL_RED_SHIFT) & 255u), float((c >> PL_GREEN_SHIFT) & 255u), float((c >> PL_BLUE_SHIFT) & 255u)) / 255.0, 1.0);
	INST[j * 4u + 3u] = vec4(len, width, margin, 0.0);
}
void main() {
	uint lid = gl_LocalInvocationID.x;
	uvec2 run = run_of(gl_WorkGroupID.x, gl_NumWorkGroups.x);
	uint carry = VOFFS[gl_WorkGroupID.x];
	for (uint base = run.x; base < run.y; base += 256u) {
		uint k = base + lid;
		uint keep = k < run.y ? visible_at(k) : 0u;
		tmp[lid] = keep;
		barrier();
		for (uint off = 1u; off < 256u; off <<= 1u) {
			uint t = lid >= off ? tmp[lid - off] : 0u;
			barrier();
			tmp[lid] += t;
			barrier();
		}
		uint j = carry + tmp[lid] - keep;
		if (keep != 0u && j < VP[VW_CAPACITY]) put(k, j);
		uint sum = tmp[255];
		barrier();
		carry += sum;
	}
}
