// A step of a bup's life in the medium: it senses the slope of the nutrient (the grid's and the clouds'), swims, pays its upkeep and grows. A step as
// short as P_FINE_STEP follows the individual run and tumble; a longer one moves it by the drift and the spread the motion table gives
// (`include/lookup.glsl`), in as many moves as the field's structure there needs.

void swim(uint i, uint d, uint l) {
	uint b = i * RECORD_WORDS;
	float x = BUPS[b + R_X], y = BUPS[b + R_Y], dx = BUPS[b + R_DX], dy = BUPS[b + R_DY];
	float energy = BUPS[b + R_ENERGY], mass = BUPS[b + R_MASS];
	float speed = BUPS[b + R_SPEED], sense = BUPS[b + R_SENSE], metab = BUPS[b + R_METABOLISM], drag = P[P_DRAG_UPKEEP] * BUPS[b + R_SPEED] * BUPS[b + R_SPEED], donor = BUPS[b + R_DONOR];  // (the drag cost from the speed gene)
	float delta = P[P_DELTA];
	uint s = DISH_STREAM(d, l, 12345U);  // (this dish's stream, this step, this bup)
	float size = sqrt(mass);
	float srange = sense * sqrt(size / P[P_REFERENCE_SIZE]);
	float sense_k = P[P_GRADIENT_NOISE] * (P[P_REFERENCE_SENSE] / srange);
	float radius = DPF(d, DP_RADIUS);
	float limit = radius - 0.5 * mass * P[P_MASS_UM];
	float nw2 = limit > 0.0 ? limit * limit : -1.0;
	float hx = 0.0, hy = 0.0, hl = 0.0; bool pending = false;
	float floor_c = P[P_DETECTION_FLOOR], noise_ref = DPF(d, DP_NOISE_REFERENCE);
	// what it reads at the start, and from the clouds that reach it how finely to cut its step
	float c0, gx0, gy0; readf_d(d, x, y, c0, gx0, gy0);
	float pc, pgx, pgy, sig; puffs_at_d(d, x, y, pc, pgx, pgy, sig);
	c0 += pc; gx0 += pgx; gy0 += pgy;
	int moves = 0;
	bool fine = P[P_MOVES] > 0.5 && delta <= P[P_FINE_STEP];  // (a step as short as the fine step: it follows the individual run and tumble)
	if (P[P_MOVES] > 0.5 && !fine) {
		float structure = min(DPF(d, DP_SPACING), 2.0 * sig);
		float sc = max(1.0, structure / max(P[P_MOTION_STRUCTURE], 1.0));
		moves = max(1, int(ceil(delta / (P[P_MOTION_STEP] * sc * sc))));
	}
	float sub = delta / float(max(moves, 1));
	for (int m = 0; m < moves; m++) {
		float c, gx, gy;
		if (m == 0) { c = c0; gx = gx0; gy = gy0; }
		else {
			readf_d(d, x, y, c, gx, gy);
			float qc, qgx, qgy, qs; puffs_at_d(d, x, y, qc, qgx, qgy, qs);
			c += qc; gx += qgx; gy += qgy;
		}
		float lx = gx / (floor_c + c), ly = gy / (floor_c + c);
		float glen = sqrt(lx * lx + ly * ly);
		float err = min(sense_k * sqrt(noise_ref / max(c, 1e-5)), 5.0);
		float f, along, across; lookup(speed * glen, err, f, along, across);
		float kick = 2.0 * speed * speed * sub;
		float up = gauss(s) * sqrt(along * kick);
		float side = gauss(s) * sqrt(across * kick);
		float sx = up, sy = side;
		if (glen > 1e-9) {
			float ux = lx / glen, uy = ly / glen;
			up += speed * f * sub;
			sx = ux * up - uy * side;
			sy = uy * up + ux * side;
		}
		x += sx; y += sy;
		float sl = sqrt(sx * sx + sy * sy);
		if (sl > 1e-6) { hx = sx; hy = sy; hl = sl; pending = true; }
		if (x * x + y * y > nw2) {
			float dist = sqrt(x * x + y * y);
			if (dist > limit && limit > 0.0) {
				float back = 2.0 * limit - dist;
				back = back < 0.5 * limit ? limit : back;
				x = x * back / dist; y = y * back / dist;
			}
			if (pending) { dx = hx / hl; dy = hy / hl; pending = false; }
			dist = sqrt(x * x + y * y);
			if (dist > limit) {
				float nx = x / dist, ny = y / dist;
				x = nx * limit; y = ny * limit;
				float dt = dx * nx + dy * ny;
				float ax = dx - nx * dt, ay = dy - ny * dt;
				float al = sqrt(ax * ax + ay * ay);
				if (al < 0.1) { float sg = u01(s) < 0.5 ? 1.0 : -1.0; ax = -ny * sg; ay = nx * sg; al = 1.0; }
				dx = ax / al; dy = ay / al;
			}
		}
	}
	if (pending) { dx = hx / hl; dy = hy / hl; }
	if (fine) {
		// It reads the nutrient where it is (on a log scale) and compares it with its own recent past, and tumbles less often while it improves; while
		// it tumbles it does not swim; a run bends a little by rotational diffusion.
		float memory = exp(-delta / P[P_MEMORY_SHORT]);
		float noise = BUPS[b + R_NOISE] * memory + sqrt(1.0 - memory * memory) * gauss(s);
		float signal = log(1.0 + c0 / floor_c);
		float fast = BUPS[b + R_FAST], slow = BUPS[b + R_SLOW];
		if (fast < 0.0) { fast = signal; slow = signal; }  // (none read yet)
		fast += (signal - fast) * (1.0 - memory);
		slow += (signal - slow) * (1.0 - exp(-delta / P[P_MEMORY_LONG]));
		float err_now = min(sense_k * sqrt(noise_ref / max(c0, 1e-5)), 5.0);
		float rate = P[P_TUMBLE_BASE] * clamp(1.0 - P[P_CHEMOTAXIS_GAIN] * (fast - slow + err_now * noise), P[P_TUMBLE_UP_FACTOR], 1.0);
		float tumbling = BUPS[b + R_TUMBLING];
		if (tumbling > 0.0) {
			tumbling -= delta;
		} else {
			float turn;
			if (u01(s) < rate * delta) {
				tumbling = P[P_TUMBLE_SECONDS];
				turn = gauss(s) * P[P_TUMBLE_TURN_SPREAD] + P[P_TUMBLE_TURN_MEAN];
				if (u01(s) >= 0.5) turn = -turn;
			} else {
				turn = gauss(s) * P[P_ROTATIONAL_DIFFUSION] * sqrt(delta);
			}
			float cs = cos(turn), sn = sin(turn);
			float ndx = dx * cs - dy * sn, ndy = dx * sn + dy * cs;
			float nl = sqrt(ndx * ndx + ndy * ndy);
			if (nl > 0.0) { dx = ndx / nl; dy = ndy / nl; } else { dx = ndx; dy = ndy; }
			x += dx * speed * delta; y += dy * speed * delta;
		}
		float dist = sqrt(x * x + y * y);
		if (dist > limit) {  // (the wall: it is turned along it, and slides until a tumble frees it)
			float nx = x / dist, ny = y / dist;
			x = nx * limit; y = ny * limit;
			float dt = dx * nx + dy * ny;
			float ax = dx - nx * dt, ay = dy - ny * dt;
			float al = sqrt(ax * ax + ay * ay);
			if (al < 0.1) { float sg = u01(s) < 0.5 ? 1.0 : -1.0; ax = -ny * sg; ay = nx * sg; al = 1.0; }
			dx = ax / al; dy = ay / al;
		}
		BUPS[b + R_FAST] = fast; BUPS[b + R_SLOW] = slow; BUPS[b + R_NOISE] = noise; BUPS[b + R_TUMBLING] = tumbling;
	} else {
		BUPS[b + R_FAST] = -1.0;  // (the signal memory isn't kept up while drifting)
	}
	BUPS[b + R_X] = x; BUPS[b + R_Y] = y; BUPS[b + R_DX] = dx; BUPS[b + R_DY] = dy;
	// then it pays its upkeep and grows (with the stationary phase on, a bup at the growth floor pays only the starving maintenance, from the
	// reserve and then from its body)
	if (((DPU(d, DP_FLAGS) >> DPF_STATIONARY) & 1u) != 0u && energy <= P[P_MAINTENANCE_FLOOR]) {
		energy -= P[P_STARVE_COST] * mass * delta;
		if (energy < 0.0) { mass += energy / P[P_COST_PER_MASS]; energy = 0.0; }
		BUPS[b + R_ENERGY] = energy; BUPS[b + R_MASS] = mass;
		return;
	}
	float upkeep = DPF(d, DP_UPKEEP_SCALE) * (P[P_BASE_UPKEEP] + P[P_MAINTENANCE_PER_MASS] * mass) + drag * size + P[P_SENSE_UPKEEP] * sense;
	energy -= upkeep * delta;
	if (energy > P[P_MAINTENANCE_FLOOR]) {
		int rl = int(BUPS[b + R_REACH] + 0.5);
		float raised = float((rl & 3) + ((rl >> 2) & 3) + ((rl >> 4) & 3) + ((rl >> 6) & 3));
		float grow = min(P[P_GROWTH_RATE] * metab * mass * delta * (donor > 0.5 ? 1.0 - P[P_DONOR_COST] : 1.0) * max(0.2, 1.0 - P[P_REACH_COST] * raised) * (((rl >> 8) & 3) == 2 ? 1.0 - P[P_KEY_COST] : 1.0), (energy - P[P_MAINTENANCE_FLOOR]) / P[P_COST_PER_MASS]);  // (a donor, and a bup with raised ceilings, give up a share of their growth)
		energy -= grow * P[P_COST_PER_MASS];
		mass += grow;
	}
	BUPS[b + R_ENERGY] = energy; BUPS[b + R_MASS] = mass;
}
