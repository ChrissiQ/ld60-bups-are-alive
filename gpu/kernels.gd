class_name GpuKernels
extends RefCounted
## What the kernels' GLSL sources and the host agree on besides the layouts (gpu/gpu_layout.gd): the type of each buffer, which buffers are
## another's view or another's pair, and how many groups a pass is dispatched with.
##
## The kernels are written in gpu/src/, one file each (gpu/src/<folder>/<kernel>.glsl, with what they share in gpu/src/include/; how a file is made:
## tools/kernel_sources.gd). After editing one run tools/gen_gpu_shaders.gd, which writes the shader files the game imports (gpu/shaders/),
## and then `godot --headless --path . --import` (tests/gpu_shaders_test.gd checks both were done). Any change to the model must be made in the
## kernels. The `pool_*` kernels run over the pooled world, `ev_deposits` applies a dish's deposits, and the `view_*` and `density_*`
## kernels run on the main device.

## The element type of each buffer a kernel binds.
const TYPES := {
	"P": "float", "BUPS": "float", "BUPS2": "float", "CHILD": "float", "WANT": "float", "SQUAREOF": "int", "CONC": "float", "EFF": "float",
	"OWNER": "int", "INSIDE": "int", "DLO": "uint", "DHI": "uint", "RLO": "uint", "RHI": "uint", "ALO": "uint", "AHI": "uint",
	"SCALE": "float", "TABLE": "float", "WGT": "float", "SURV": "uint", "KID": "uint", "EXCS": "uint", "EXCK": "uint",
	"PUFF": "float", "PUFF2": "float", "PUFF_V": "vec4", "PUFF2_V": "vec4", "PDLO": "uint", "PDHI": "uint", "PSCALE": "float",
	"BINC": "uint", "BINS": "uint", "BCUR": "uint", "BMARK": "uint", "BMARK2": "uint", "BINDISH": "uint", "ENT": "uint", "ENTD": "vec4", "EVR": "int", "EVP": "float", "EVSQ": "int", "EVSA": "float",
	"PQ": "float", "PR": "float", "DPLO": "uint", "DPHI": "uint", "WANTC": "float", "PAL": "uint", "PEXC": "uint",
	# acetate, the second nutrient: its grid (and the copy diffusion needs), the bups' wants and the places they take from, the per-cell sums of what is wanted and let go (2^30 to the unit, two words each) and the share of the want each cell can give
	"CONC2": "float", "CONC2B": "float", "WANT2": "float", "SQUARE2": "int", "AWLO": "uint", "AWHI": "uint", "ADLO": "uint", "ADHI": "uint", "SCALE2": "float",
	# the snapshot with the gradient: each cell's concentration, its central difference in x and its central difference in y (EFF4, a vec4
	# a cell), packed by pool_grad so the swimmers and the probes read the field and its gradient in four vector taps and no divisions
	"EFF4": "vec4",
	# the neighbourhoods of the dishes (`include/nearby.glsl`): two words each, the bups in it and their growth, packed at the dish's first squares
	"NEARBY": "uint",
	# The bup records read as integers: a record holds its id as two uint words (0 and 21), and an id below 2^23 is a denormal float
	# pattern that a float-typed move may flush, so ids are read through the uint views and records are moved whole through the
	# uvec4 views (16 bytes at a time, so that neighbouring threads touch neighbouring memory). Never copy a record as floats.
	"BUPS_U": "uint", "CHILD_U": "uint", "BUPS_V4U": "uvec4", "BUPS2_V4U": "uvec4", "CHILD_V4U": "uvec4",
	# The game's side (scripts/sim/): the family events of a batch (EVB births, EVD deaths) and the stats' partial sums (SPART).
	"EVB": "uint", "EVD": "uint", "SPART": "float",
	# The pooled world (gpu/gpu_layout.gd, "the pooled world"): the world's totals (WORLD, WD_*), the dish tables (DISHP: DP_* words, floats
	# by their bits; DSTATE: DS_* words), the dish row of each block of BLK_SLOTS slots for the records in BUPS (BLKDISH) and in BUPS2
	# (BLKDISH2), the dish row of each field cell (SQUAREDISH), and the pipette's scratch (PIPDST).
	"WORLD": "uint", "DISHP": "uint", "DSTATE": "uint", "BLKDISH": "uint", "BLKDISH2": "uint", "SQUAREDISH": "uint", "PIPDST": "uint",
	# the clouds' concentration a bup read in the pooled demand, which the pooled uptake reads again (CLOUDC)
	"CLOUDC": "float",
	# the fused field pass's tiles (`pool_fdiff`): the dish row and tile number of each
	"TILES": "uint",
	# the scans' scratch (the sums and offsets of a grid scan's groups)
	"BSUM": "uint", "BOFF": "uint", "PSUM": "uint", "POFF": "uint", "HSUM": "uint", "HOFF": "uint", "GSUM": "uint", "GOFF": "uint",
	# the first slots a step's deaths write for each dish, clouds then husks (CBASE), and each dish's live clouds and husks (CLIVE)
	"CBASE": "uint", "CLIVE": "uint",
	# the husks (gpu/kernels_husks.gd): 8 floats a husk (HUSK, HUSK2), the pieces due now (HDUE) and their scan (HEXC), the alive marks (HAL) and
	# their scan (HKEEP), the pointer's questions (HNQ) and answers (HNR), the view's count (HVC)
	"HUSK": "float", "HUSK2": "float", "HDUE": "uint", "HEXC": "uint", "HAL": "uint", "HKEEP": "uint", "HNQ": "float", "HNR": "uint", "HVC": "uint",
	# the bups' lives (gpu/kernels_life.gd): the next layout (DNEXT) and the donors' index
	"DNEXT": "uint", "CBKT": "uint", "DCNT": "uint", "DOFF": "uint", "DLIST": "uint", "DBIT": "uint",
	# the stats samples of the dishes (STATS), the field edits (EDC squares, EDA concentrations), the goals' question (FRQ), the tracked bups (TQ)
	# and their records (TR), the probes' points (SPQ) and answers (SPR), a published picture's words (PIX)
	"STATS": "uint", "EDC": "int", "EDA": "float", "FRQ": "uint", "TQ": "uint", "TR": "uint", "SPQ": "float", "SPR": "float", "PIX": "uint",
	# the pictures (gpu/kernels_draw.gd)
	"INST": "vec4", "PAYLOAD": "uvec4", "IDTEX": "uint", "PREVXY": "uint", "PICN": "uint", "SLOTHEAD": "uint", "HAZEPIX": "uint", "STEERPIX": "uint",
	"FAINTLO": "uint", "FAINTHI": "uint", "THUMBN": "uint", "THUMBMAX": "uint", "THUMBS": "uint", "VIEW": "float", "VQ": "float",
	# the main device's (gpu/kernels_view.gd)
	"VP": "uint", "VCOUNT": "uint", "VOFFS": "uint", "VPD": "uint", "VOUT": "uint", "DEN": "uint",
}

## Buffers that are another type's view of a buffer: a binding of the view's name binds the buffer named here.
const VIEWS := {
	"BUPS_U": "BUPS", "BUPS_V4U": "BUPS", "BUPS2_V4U": "BUPS2", "CHILD_U": "CHILD", "CHILD_V4U": "CHILD", "PUFF_V": "PUFF", "PUFF2_V": "PUFF2",
}

## The ping-pong pairs, by group: a kernel reads the first of a pair and a compaction writes the second, and the next pass reads the second
## through the same kernels by binding it under the first's name (a uniform set with the group flipped), so nothing is copied back. The
## records and their block table flip together at every compaction of the records; the clouds at every compaction of the clouds.
const PING_PONG := {
	"records": [["BUPS", "BUPS2"], ["BLKDISH", "BLKDISH2"]],
	"clouds": [["PUFF", "PUFF2"]],
}

# The layouts of P, the bup records (BUPS, BUPS2, CHILD), the family events (EVB, EVD), the dish tables and the stats samples (STATS) are in
# gpu/gpu_layout.gd (GpuLayout): a kernel uses their names (P[P_DELTA], BUPS[b + R_MASS], WORLD[WD_SLOTS], ...), which the generator declares
# in its shader file. The bup record is the layout of an exported state, the events those of the family store. The entries of P that depend on
# the step's length or on the batch's plan (the "batch" kind there, and the diffusion's k in the push constant) are set for every batch.
# PUFF: 8 floats each: x, y, mass, variance, cut, alive, reach^2, sigma.
# EVB / EVD: EVENT_SETS sets of P_EVENT_CAPACITY events each (a batch writes set `pcs.pb` in `pool_events`).

## The frame's questions have room for this many fractions (as scripts/game/dish.gd reads it: the dish keeps no more fractions asked).
const FRACTIONS := GpuLayout.FRACTIONS


## The groups of 64 a per-bup kernel of the pool is dispatched with, for `slots` slots in use (the host's last WORLD[WD_SLOTS]; only the
## speed depends on it): about two slots a thread, from 64 groups up to 16,384 (measured on an M1 Pro, at 2M bups: 16,384 groups within 1.02
## of a thread a slot for swim, life, compact and copy; 4,096 groups 1.19, with compact's and copy's memory traffic starved).
static func bup_groups(slots: int) -> int:
	return clampi(ceili(slots / 128.0), 64, 16384)


## The groups of a grid scan of `elements` (gpu/src/include/scan_chunks.glsl): each group scans a chunk of
## elements / groups, then one group scans the groups' sums, so the cost is least near sqrt(elements) / 2.8 groups (measured on an M1 Pro: best at about 512 at 2.1M elements and at
## 100 to 200 at 100k).
static func scan_groups(elements: int) -> int:
	return clampi(int(sqrt(float(elements)) * 0.35), 1, 4096)


## The buffer that a binding named `binding` binds: the buffer it is a view of (VIEWS), and, when its pair's group of PING_PONG is in
## `flipped`, the other half of the pair.
static func physical(binding: String, flipped: Array = []) -> String:
	var b: String = VIEWS.get(binding, binding)
	for group: String in flipped:
		assert(PING_PONG.has(group), "no ping-pong group %s" % group)
		for pair: Array in PING_PONG[group]:
			if b == pair[0]:
				return pair[1]
			if b == pair[1]:
				return pair[0]
	return b


## `text` with what follows `//` in each line left out (the kernels have no other comments).
static func without_comments(text: String) -> String:
	var lines := []
	for line in text.split("\n"):
		var comment := line.find("//")
		lines.append(line if comment < 0 else line.substr(0, comment))
	return "\n".join(lines)
