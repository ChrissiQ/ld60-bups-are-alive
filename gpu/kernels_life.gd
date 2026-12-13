class_name GpuKernelsLife
extends RefCounted
## The bups' lives (their kernels: gpu/src/life/): the order of a step's kernels, and the numbers and buffers they share with the host.
##
## A dish's bups are the segment of slots it occupies (BLKDISH, DS_START, DS_COUNT); its random streams, ranks, ids, limit and counters are
## its own (keyed by the bup's place l in its segment), so a dish's run is the same alone or among others. A step's order:
##   pool_conj_clear, pool_conj_count, pool_conj_scan_*, pool_conj_scatter, pool_conj_apply (conjugation)
##   pool_life (the host counts the donors in `pool_apply_count` and runs conjugation and life in `pool_ac_conj_life` and `pool_donor_life`),
##   pool_scan_s_* (SURV -> EXCS), pool_scan_k_* (KID -> EXCK), pool_finalize, pool_slot_check
##   (the death clouds read: SURV 0 for a bup not kept, R_PY -2 for one dead of starvation or chance, its rank among its dish's dead
##   l - (EXCS[i] - DN_SURV_BASE), the dish's dead DS_COUNT - DS_SURVIVORS)
##   pool_events, pool_blk_fill, pool_compact (into the other half), pool_setcount (pa 1), then the halves swap (GpuKernels.PING_PONG)
## and a batch begins with pool_ev_begin. The pipette's retarget pass, at the head of a batch after pool_ev_begin:
##   pool_pip_mark, pool_scan_s_*, pool_pip_final, pool_slot_check, pool_pip_scatter, pool_blk_fill, pool_setcount (pa 0), the halves
##   swap, then the stats (pool_stats1, pool_stats2) over the new layout.
## Segments lie in the order of their dishes' rows: a compaction or a retarget places each running row's segment after the rows before
## it, so a segment the host writes anywhere (a new dish, a thaw) is in row order after the next pass.
## The scratch buffers these kernels add (uint words): DNEXT (the step's per-dish words DN_*, D_MAX + 1 rows of DN_WORDS: the last row's
## first word is the next layout's slots), CBKT (a slot each: a donor's bucket or NOT_DONOR), DCNT and DOFF (a word a bucket:
## conj_buckets(slots)), DBIT (a bit a bucket: the buckets that hold a donor), DLIST (a slot each: the donors by bucket), GSUM and
## GOFF (GpuKernels.scan_groups' most groups: a grid scan's sums and offsets).

const DN_WORDS := 8  ## words of a dish's row of DNEXT
const DN_START := 0  ## the dish's first slot in the next layout
const DN_SIZE := 1  ## its segment's slots in the next layout (its count rounded up to whole blocks; 0 for a row not running)
const DN_SURV_BASE := 2  ## EXCS at the dish's first slot (the kept, or in a retarget the moved, bups of the dishes before it)
const DN_KID_BASE := 3  ## EXCK at the dish's first slot
const DN_BIRTH_BASE := 4  ## the event ring's place of the dish's first birth of the step
const DN_DEATH_BASE := 5  ## and of its first death
# (words 6 and 7 are spare)
const DN_TOTAL_WORD := GpuLayout.D_MAX * DN_WORDS  ## the word of DNEXT that holds the next layout's slots in use
const DNEXT_WORDS := (GpuLayout.D_MAX + 1) * DN_WORDS
const CONJ_MIN_BUCKETS := 65536  ## the fewest buckets of the donors' index
const POOL_ROWS_PER_THREAD := GpuLayout.D_MAX / 256  ## pool_finalize and pool_pip_final: one group of 256 threads over every row


## The buckets of the donors' index for a pool of `slots` slots in use (the kernels work it out from WORLD[WD_SLOTS] the same way: gpu/src/include/conj_buckets.glsl): a
## quarter of the next power of two, and at least CONJ_MIN_BUCKETS. DCNT and DOFF hold this many for the most slots the pool can have.
static func conj_buckets(slots: int) -> int:
	var p := 2
	while p < slots:
		p <<= 1
	return maxi(CONJ_MIN_BUCKETS, p >> 2)
