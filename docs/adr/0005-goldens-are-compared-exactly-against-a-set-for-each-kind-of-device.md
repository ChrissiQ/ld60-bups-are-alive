# Goldens are compared exactly, against a set for each kind of device

The goldens show that a refactor changed nothing, so the run is compared with them byte for byte: any tolerance would let a small change in behaviour through. A run is deterministic per seed on one device, but another GPU or driver gives other bits, so each kind of device (its rendering driver and its vendor, as `tests/sim/goldens_test.gd` names it) has its own set under `tools/gpu/golden`, recorded on it from the same code, and a device with no set skips. In CI everything that decides the software driver's bits is pinned in `.github/workflows/sim-tests.yml`: the runner image, the Mesa and LLVM packages, and llvmpipe's vector width.

## Considered options

- **One set, compared within tolerances**: a refactor that changes behaviour a little passes, which is the failure the goldens are there to catch.
- **The software driver unpinned**: Ubuntu's updates replace Mesa, and llvmpipe takes its vector width from the runner's CPU; at 128 bits a run gives other bits than at 256 (measured on Mesa 26.0, forcing SSE 4.1; a CPU without AVX2 and FMA at 256 bits changed nothing).

## Consequences

- Two cards of one vendor on one driver are taken to give the same bits. The first that does not fails until it has a set of its own.
