// FLAG(d, f): flag f (a DPF_* bit) of dish row d (a kernel that uses it binds DISHP).

#define FLAG(d, f) ((DPU(d, DP_FLAGS) & (1u << (f))) != 0u)
