class_name GpuKernelsView
extends RefCounted
## The main device's kernels of the pooled world's picture (gpu/src/view/): they read the payload the simulation publishes into a
## shared texture (one texel a bup of the main-view dish, GpuLayout.PL_*; its ids and its place in the picture before in a second texture,
## GpuLayout.IDT_* and IDS_PREV_*) and write the bups' MultiMesh (ViewRenderer, scripts/sim/view_renderer.gd), and answer the pointer's
## questions. Every one of them takes a bup where it is drawn this frame: between its place before and its place in the picture, the
## share VW_T of the way (`place_at`, gpu/src/include/view.glsl), so the drawing, the picks and the places looked up agree. They never run on the simulation's
## device. The textures are imported in a format other than the one the simulation made them in (RGBA32UI as RGBA32I, both: see
## ViewRenderer), so the kernels read them as signed images and take the bits back as unsigned.
##
## view_build, every frame the camera, the payload or the share of the way between pictures changed, a stream compaction in the dish's
## own order over G groups of 256 (each group a run of texels, as a grid scan cuts them; few dispatches, each texel read twice, nothing per texel written
## but the instances):
## - view_count: each group counts the bups of its run whose quad reaches into the camera's rectangle (VCOUNT, a word a group);
## - view_sums: an exclusive prefix sum of the groups' counts (VOFFS);
## - view_scatter: each group goes through its run again a tile at a time, and each visible bup's instance goes to its place among the
##   visible ones (the draw order is the payload's: where bups overlap the later still shows, and nothing flickers), written with no trail: its length and width no less than the least footprint in screen pixels, a margin of a
##   pixel, its colour;
## - view_tail: the instances past the visible ones, up to the slots drawn, written as nothing, and the visible count for the host.
## The questions (the pointer's pick; the nearest bup and how many are near; where the bups the rings follow are):
## view_pick, view_pick2, view_answer, after view_build in the same list.

## VP: the build's parameters, one word each (floats by their bits), written by the host before the list.
const VW_COUNT := 0  ## the payload's bups (texels read)
const VW_X0 := 1  ## the camera's rectangle in dish-local µm: left, top, right, bottom
const VW_Y0 := 2
const VW_X1 := 3
const VW_Y1 := 4
const VW_PIXEL := 5  ## µm to a screen pixel
const VW_SLOTS := 6  ## the instances drawn (the MultiMesh's visible instances): those past the visible bups are written as nothing
const VW_CAPACITY := 7  ## the instances the MultiMesh's buffer holds
const VW_PICK := 8  ## 1: answer the pick at VW_PICK_X, VW_PICK_Y (µm) within the slack VW_SLACK, and count the bups within VW_NEAR
const VW_PICK_X := 9
const VW_PICK_Y := 10
const VW_SLACK := 11
const VW_NEAR := 12
const VW_FINDS := 13  ## 1: find the bups VW_FIND (FINDS ids, the low word then the high; an unused one all ones)
const VW_FIND := 14
const FINDS := 2  ## the bups whose place is looked up a frame (the selected and the hovered: their rings)
const VW_DENSITY := VW_FIND + 2 * FINDS  ## 0: the capsules for every bup; 1: the bups under their least footprint are splatted (below), not drawn
const VW_DEN_W := VW_DENSITY + 1  ## the density picture's size in pixels (the camera's rectangle over the pixel)
const VW_DEN_H := VW_DENSITY + 2
const VW_T := VW_DEN_H + 1  ## the share of the way from each bup's place before to its place in the picture it is drawn at this frame (float, 0 to 1)
const VW_WORDS := VW_T + 1

## VOUT: the build's answers, read back by the host a frame or two later.
const VO_VISIBLE := 0  ## the visible bups (instances written)
const VO_D2 := 1  ## the pick's least d² (float bits; all ones: none in reach)
const VO_INDEX := 2  ## the picked texel (all ones: none)
const VO_NEAREST := 3  ## the nearest bup's d² (float bits; all ones: no bups)
const VO_NEAR := 4  ## the bups within VW_NEAR of the pick's point
const VO_FOUND := 5  ## FINDS texels of the bups looked up (all ones: not in the payload)
const VO_PICKED := VO_FOUND + FINDS  ## the picked bup: id low, id high, x, y (where it is drawn), length (µm)
const VO_PLACE_WORDS := 5
const VO_PLACES := VO_PICKED + VO_PLACE_WORDS  ## each found bup: id low, id high, x, y, length
const VO_LARGE := VO_PLACES + FINDS * VO_PLACE_WORDS  ## density mode: the bups that are not under their least footprint (the capsule path draws them; none: it need not run)
const VO_WORDS := VO_LARGE + 1

## Density mode: a bup under its least footprint (its length below Bup.MIN_VISIBLE_LENGTH_PX
## screen pixels: the capsule is then the least footprint, a rod of that length and width) adds its coverage to the pixels it lies on
## instead of being drawn. A pixel's coverage is what the capsule path's blending leaves: 1 - the product of what each footprint leaves uncovered of
## it, so each footprint adds L = -ln(1 - its share of the pixel) to a sum, and the pixel's coverage is 1 - exp(-sum L): one bup on a
## pixel covers what its share is, and a crowd saturates. Two uint words a pixel are used in DEN: the L sum (word 4, in 1/DENSITY_ALPHA_SCALE;
## at least 1 so a faint footprint still counts) and the winner's key (word 5); words 0-3 are not used. The L sum wraps at 790,000 bups' worth.
## The colour is one covering bup's, not a mean (a mean of many random colours goes grey where a capsule's painter's order stays vivid).
## Each tap does atomicMax(key) on word 5, key = an 8-bit score above the bup's 24-bit colour; the score is a hash of the bup's index (the
## same for all its taps, so a bup is one contender) times its share of that pixel, so a bup that barely touches a pixel rarely wins it and
## a bup that covers it often does. A bup competes in each pixel it touches. density_resolve writes the picture the canvas draws over the
## dish: the winner's colour with the coverage. A bup's footprint is shared among the four pixels whose middles are nearest it (bilinear
## taps: a square pixel's worth of it spread as it overlaps them).
const DENSITY_ALPHA_SCALE := 1024
const DENSITY_WORDS := 6  ## the words a pixel: word 4 the L sum, word 5 the winner's key (words 0-3 unused)

## The kernels density mode adds (made only when it is on: a density kernel that does not build must not stop the capsule path drawing the bups).
const DENSITY_KERNELS := ["density_clear", "density_splat", "density_resolve"]
