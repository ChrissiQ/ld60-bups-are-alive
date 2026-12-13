class_name GpuKernelsDraw
extends RefCounted
## The pictures' numbers that the drawing's kernels (gpu/src/draw/) share with the host. The drawing's constants that the host sets are slots of P
## (P_MIN_LENGTH_PX to P_MAX_TRAIL_PX, gpu/gpu_layout.gd).
##
## The outputs are storage buffers laid out as the textures they stand for: PAYLOAD one uvec4 a texel, IDTEX and PREVXY two words a texel,
## HAZEPIX and STEERPIX one RGBA8 word a cell (red in the low byte, the way `haze_bytes` and `steer_bytes` lay their bytes), THUMBS the
## atlas, one RGBA8 word a texel. INST is the MultiMesh's instances (RenderingServer.multimesh_get_buffer_rd_rid, or a plain buffer in
## tools), 16 floats each as RenderingServer.multimesh_set_buffer takes them for 2D with colours and custom data: x.x, y.x, 0, origin.x |
## x.y, y.y, 0, origin.y | colour r, g, b, a | custom: length, width, margin, trail (what ViewRenderer.BUP_SHADER reads). Four vec4 per instance.

const THUMB_TILE := 64  ## a dish's thumbnail tile: THUMB_TILE x THUMB_TILE texels
const THUMB_ATLAS := 2048  ## the atlas's width and height in texels: THUMB_ATLAS / THUMB_TILE tiles a row, so D_MAX tiles fill it
const FAINT_UNIT := 4096.0  ## the clouds' concentration in a cell of the main view is summed at FAINT_UNIT x 2^30 to the unit (`pool_view_faint`)
