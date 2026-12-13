class_name GpuKernelsClouds
extends RefCounted
## How the pool holds the plankton clouds, and the numbers their kernels (gpu/src/clouds/) share with the host.
##
## The pool's clouds are one PUFF array of every dish's: a cloud's word 5 is the float with the bits PUFF_ROW_BASE + its dish's row (0.0:
## no cloud), so `alive` stays `>= 0.5`, the row travels with the cloud through every copy and compaction, and no second array is read
## by the kernels that already read the record. (A separate PDISH array would cost 4 B a slot, a binding in every kernel that finds a cloud
## and a copy in the compaction, for the same information.) Slots are taken in the order (step, dish, rank), the dish's lone order, and a
## dish's own slot counter DS_CLOUD_SLOTS is virtual: raised by every append, and set to the dish's live clouds at its cadence, so
## whether a cloud finds room never depends on another dish. A dish's squares, bins and entries are in the pool's arrays at its own bases.
## The pool's physical cloud slots are WORLD[WD_PUFF_CAPACITY] (its list entries WORLD[WD_ENTRY_CAPACITY]), its bins WORLD[WD_BINS]
## (uints: a float holds a count exactly only up to 2^24). WORLD[WD_CLOUD_SLOTS] is the physical top of PUFF. The events a step brings
## (EVR, EVP, EVSQ, EVSA) are ordered by dish row; a cloud's EVP word 5 is its row word, and a cloud event whose word 4 (cut) is negative is a plankton husk (mass: its energy).

const ENTRIES_PER_SLOT := 12  ## the list entries a physical cloud slot starts with: the entry buffers are never smaller than this times the slots, and grow past it with what the lists ask for (`SimArena.ensure_entries`)
## The most entries one cloud can have (the bins its reach covers; its reach is at most about 6.5 of its sigma, as its sigma is at most a bin
## `DP_BIN_SIZE`, the bin being half a grid square and the handover half a grid square: (2 x 6.5 + 2)^2 = 225, for a bin of 1 µm and a cloud of a million
## energy; the game's dishes have bins of 30 µm and up and clouds of thousands, which reach 3 to 5 bins each way). A dish's list quota is this times
## its cloud quota, so the quota's cut never fires before the cloud quota does.
const ENTRIES_PER_CLOUD_MOST := 256
