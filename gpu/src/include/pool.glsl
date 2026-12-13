// What the pooled world's kernels share. A kernel over the pool is written as a function of one item and ends with the loop that calls it, which is
// its `main`: every thread takes the items gid, gid + the grid's threads, ... up to a bound read on the device, so a kernel is dispatched with a
// fixed number of groups whatever the counts (`GpuKernels.bup_groups`) and pays nothing for empty slots. A `return` in the function goes on to the
// thread's next item. The loops, and the buffers they bind besides the kernel's own:
// - GRID_LOOP(F, BOUND): F(k) for every k < BOUND (an expression; a kernel over pieces of records, say).
// - SLOT_LOOP(F): F(i, d, l) for every slot i < WORLD[WD_SLOTS]: d the row of the slot's dish (NO_DISH for a block of no dish, l then NO_DISH too), l
// its place in the dish's segment (l >= DS(d, DS_COUNT): a slot past the dish's bups). WORLD, BLKDISH, DSTATE.
// - BUP_LOOP(F): F(i, d, l) for every slot that holds a bup: i the slot (the record's place), d the dish's row, l the bup's place in its dish (its
// random streams and its ranks are keyed by l, so a dish's run does not depend on where its segment lies). WORLD, BLKDISH, DSTATE.
// - BLOCK_LOOP(F): F(k, d) for every block k of BLK_SLOTS slots (a kernel of BLK_SLOTS threads, one a slot of the block, that shares memory across
// them): d the block's dish row or NO_DISH, the same for every thread of the group, so F may use barrier(). WORLD, BLKDISH.
// - SQUARE_LOOP(F, BOUND): F(c, d, l) for every field cell c < BOUND that belongs to a dish: d its row, l its place in the dish's grid (l /
// DP_SQUARES across). SQUAREDISH, DISHP.
// The dish's own words: DS(d, word) (DSTATE, read or written), DPU(d, word) and DPF(d, word) (DISHP as uint or float), DISH_STREAM(d, l, salt) the
// random stream of the dish's bup l this step (from the dish's seed and step and the place l), DISH_KEY(d) the key of the dish's step (its seed and
// step). LEDGER(d, term, amount) adds an amount to term LG_* of the dish's energy ledger while WORLD[WD_LEDGER] is on (a branch every thread takes
// alike, so the game, with it off, pays only the read of WORLD); an amount of 0 or less adds nothing, so a flow of either sign is two calls, its loss
// to one term and its negation to LG_MADE.

#define DS(d, w) DSTATE[(d) * DS_WORDS + (w)]
#define DPU(d, w) DISHP[(d) * DP_WORDS + (w)]
#define DPF(d, w) uintBitsToFloat(DISHP[(d) * DP_WORDS + (w)])
#define DISH_KEY(d) (DS(d, DS_SEED) ^ DS(d, DS_STEP))
#define DISH_STREAM(d, l, salt) hash(hash(DS(d, DS_SEED) ^ (DS(d, DS_STEP) * 0x85EBCA6BU) ^ (salt)) + (l) * 0x9E3779B9U)
#define GRID_STRIDE (gl_NumWorkGroups.x * gl_WorkGroupSize.x)
#define GRID_LOOP(F, BOUND) void main() { uint n_ = (BOUND); for (uint k_ = gl_GlobalInvocationID.x; k_ < n_; k_ += GRID_STRIDE) F(k_); }
#define SLOT_LOOP(F) void main() { uint n_ = WORLD[WD_SLOTS]; for (uint i_ = gl_GlobalInvocationID.x; i_ < n_; i_ += GRID_STRIDE) { uint d_ = BLKDISH[i_ >> BLK_SHIFT]; if (d_ == NO_DISH) F(i_, NO_DISH, NO_DISH); else F(i_, d_, i_ - DS(d_, DS_START)); } }
#define BUP_LOOP(F) void main() { uint n_ = WORLD[WD_SLOTS]; for (uint i_ = gl_GlobalInvocationID.x; i_ < n_; i_ += GRID_STRIDE) { uint d_ = BLKDISH[i_ >> BLK_SHIFT]; if (d_ == NO_DISH) continue; uint l_ = i_ - DS(d_, DS_START); if (l_ < DS(d_, DS_COUNT)) F(i_, d_, l_); } }
#define BLOCK_LOOP(F) void main() { uint nb_ = (WORLD[WD_SLOTS] + BLK_SLOTS - 1u) >> BLK_SHIFT; for (uint k_ = gl_WorkGroupID.x; k_ < nb_; k_ += gl_NumWorkGroups.x) { F(k_, BLKDISH[k_]); barrier(); } }
#define SQUARE_LOOP(F, BOUND) void main() { uint n_ = (BOUND); for (uint c_ = gl_GlobalInvocationID.x; c_ < n_; c_ += GRID_STRIDE) { uint d_ = SQUAREDISH[c_]; if (d_ == NO_DISH) continue; uint l_ = c_ - DPU(d_, DP_FIELD_BASE), m_ = DPU(d_, DP_SQUARES); if (l_ < m_ * m_) F(c_, d_, l_); } }
#define LEDGER(d, t, amount) { if (WORLD[WD_LEDGER] != 0u) { float rest_ = (amount); uint lo_ = (d) * DS_WORDS + DS_LEDGER + 2u * (t), hi_ = lo_ + 1u; while (rest_ > 0.0) { float part_ = min(rest_, 4000.0); rest_ -= part_; uint q_ = uint(part_ * 1048576.0 + 0.5); uint old_ = atomicAdd(DSTATE[lo_], q_); if (old_ + q_ < old_) atomicAdd(DSTATE[hi_], 1u); } } }
