// What a death gives back, for each dish. The dishes' death slots follow the step's other appends in the dish order: `pool_death_bases` (one thread
// over the rows) gives each dish the first of the deaths' slots, in CBASE (the clouds') and CBASE from D_MAX + 1 (the husks'). A dish with death
// husks makes husks of its first deaths up to the room its quota leaves (`husk_room`) and clouds of the rest; a dish without gives every death back
// as a cloud. A death's rank is its place among its dish's deaths, trimmed ones counted (a trimmed one's slot stays empty).

uint deaths_of(uint d) { return DS(d, DS_COUNT) - DS(d, DS_SURVIVORS); }
uint husk_room(uint d) {
	if (((DPU(d, DP_FLAGS) >> DPF_DEATH_HUSKS) & 1u) == 0u) return 0u;
	uint hv = DS(d, DS_HUSKS), q = DPU(d, DP_HUSK_QUOTA);
	return hv < q ? min(q - hv, deaths_of(d)) : 0u;
}
