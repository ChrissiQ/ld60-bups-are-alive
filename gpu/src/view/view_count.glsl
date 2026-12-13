// The visible bups of each group's run of texels (`include/view_run.glsl`).
#pragma buffers P VP VCOUNT
layout(local_size_x = 256) in;
layout(set = 0, binding = 3, rgba32i) uniform restrict readonly iimage2D PAYTEX;
layout(set = 0, binding = 4, rgba32i) uniform restrict readonly iimage2D IDTEX;
#include "include/view.glsl"
#include "include/view_run.glsl"

shared uint total;
void main() {
	uint lid = gl_LocalInvocationID.x;
	uvec2 run = run_of(gl_WorkGroupID.x, gl_NumWorkGroups.x);
	if (lid == 0u) total = 0u;
	barrier();
	uint mine = 0u;
	for (uint k = run.x + lid; k < run.y; k += 256u) mine += visible_at(k);
	atomicAdd(total, mine);
	barrier();
	if (lid == 0u) VCOUNT[gl_WorkGroupID.x] = total;
}
