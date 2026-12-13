// Sums that many threads add to at once, in fixed point: a 64-bit unsigned number in two words (`LO`, `HI` name the two buffers), so that the sum is
// exact whatever the order the threads run in. ADD_FIXED30 (2^30 to the unit, parts of at most 3.9) and ADD_FIXED20 (2^20 to the unit, parts of at
// most 4000) add an amount; FIX30 and FIX20 read a sum back. Macros, because a function cannot take a buffer.

#define ADD64(LO, HI, cell, q_) { uint old_ = atomicAdd(LO[cell], q_); if (old_ + q_ < old_) atomicAdd(HI[cell], 1u); }
#define ADD_FIXED30(LO, HI, cell, amount) { float rest_ = amount; while (rest_ > 0.0) { float part_ = min(rest_, 3.9); rest_ -= part_; uint q_ = uint(part_ * 1073741824.0 + 0.5); ADD64(LO, HI, cell, q_) } }
#define ADD_FIXED20(LO, HI, cell, amount) { float rest_ = amount; while (rest_ > 0.0) { float part_ = min(rest_, 4000.0); rest_ -= part_; uint q_ = uint(part_ * 1048576.0 + 0.5); ADD64(LO, HI, cell, q_) } }
#define FIX30(HI, LO) (float(HI) * 4.0 + float(LO) * 9.313225746154785e-10)
#define FIX20(HI, LO) (float(HI) * 4096.0 + float(LO) * 9.5367431640625e-7)
