// The pipette's retarget: the bups of the source dish inside a disc move to the destination dish, with their ids, genes and everything else but their
// place, shifted by the disc's centre (the destination's middle); no step, no draw, no event. The push constant of every pass: pa, pb the disc's
// centre and pc its radius (µm, the source dish's own coordinates), pd the rows (source + destination x D_MAX). pool_pip_mark marks the moved bups
// (SURV 1, PIPDST their destination); after the scan of SURV, pool_pip_final gives every running row its next layout (the source less the moved, the
// destination with them after its own bups) and counts the move (DS_MOVED_OUT, DS_MOVED_IN), and pool_pip_scatter repacks the pool into the other
// half (placing no bup at or past its new dish's next count: see pool_slot_check). Ids are not touched: the world's counter is the dishes' alike.

uint pip_src() { return uint(pcs.pd) % D_MAX; }
uint pip_dst() { return uint(pcs.pd) / D_MAX; }
