class_name GpuKernelsField
extends RefCounted
## The fused field pass (`pool_fdiff`, gpu/src/field/pool_fdiff.glsl) as the host sees it: its tiles and its rounds.

const FIELD_TILE := 16  ## a tile is this many squares across
const FIELD_HALO := 3  ## the most sub-iterations a round does: each reads one square further out round the tile
const FIELD_GROUP := 256  ## the threads of a tile's group


## The rounds a dish of `iterations` (even) sub-iterations takes: the fewest of at most FIELD_HALO each, made odd.
static func field_rounds(iterations: int) -> int:
	var r := (iterations + FIELD_HALO - 1) / FIELD_HALO
	return r if r % 2 == 1 else r + 1


## The sub-iterations of round `r` of a dish of `iterations`: an even share of them, 1 to FIELD_HALO.
static func round_steps(iterations: int, r: int) -> int:
	var rounds := field_rounds(iterations)
	return (iterations * (r + 1)) / rounds - (iterations * r) / rounds


## The tiles across a dish of `n` squares across.
static func tiles_across(n: int) -> int:
	return (n + FIELD_TILE - 1) / FIELD_TILE
