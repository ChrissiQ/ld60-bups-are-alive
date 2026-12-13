// The main-view dish's records as picture words, one thread a texel of dish row `pcs.pa`'s bups, for the whole last row of the texture and no further
// than the `pcs.pb` texels the buffers hold (the count is DSTATE's when the kernel runs, after the steps of its list, which the host does not know
// when it sizes them): a dead bup (the marker R_PY = -2 that `pool_life` leaves until `pool_compact`) and the texels past the dish's bups are zero
// (length 0: nothing drawn), but for a dead bup's id, which keeps the ids in their order. The length is the body's true length, with no minimum and
// no trail; the angle is where it faces. The picture goes into slot `pcs.pc` of PAYLOAD, IDTEX and PREVXY (`pcs.pb` texels a slot), what it holds
// into the slot's SLOTHEAD row, and the count it was made from into PICN[`pcs.pd` % 8] (the host zeroes it first, so a dish with no bups reads 0).
// `pcs.pd` / 8 % 8 is the slot the picture before it was made in (SimCore._picture_slots), and `pcs.pd` of 64 or more says no step ran since that
// picture (a pass of no steps: an edit, a question, the view asked again): the bups are where they were, so a bup found there takes that picture's
// place before, and the motion the picture before showed goes on (WorldClient's playout puts such a picture in the place of the one before it).
// PREVXY is where each bup was in that picture (when it was of the same dish row), found by its id: a dish's bups lie in the rising order of their
// ids (compaction keeps the survivors' order and puts the newborns, whose ids are past every older one, after them; a pipette's moved bups keep their
// order), so a search over the picture before finds a bup that was in it. The bups of that picture that are still here come first, in its order, so
// one at texel k was at texel k or past it: the search starts there and gallops (1, 2, 4... texels on) to a texel at or past its id, then halves the
// last stretch. A bup that was not in the picture before (a newborn, a bup moved in, the first picture of a dish) has its place in this picture
// there, and so would one out of that order, which is then drawn without moving from where it was.
#pragma buffers P DSTATE BUPS BUPS_U PAYLOAD IDTEX PICN PREVXY SLOTHEAD
layout(local_size_x = 64) in;
#include "include/pool.glsl"

// Godot's Color.from_hsv (core/math/color.cpp, Color::set_hsv), in floats as there: the hue scaled to six sectors, wrapped as C's fmod wraps (keeping
// the sign), and the sector's channels. Colours are made here, not in dish.gd or genome.gd, because the picture is made on the GPU: this is the
// colour each bup gets.
vec3 from_hsv(float h, float s, float v) {
	if (s == 0.0) return vec3(v);
	h *= 6.0;
	h = h - 6.0 * trunc(h / 6.0);
	int i = int(floor(h));
	float f = h - float(i);
	float p = v * (1.0 - s), q = v * (1.0 - s * f), t = v * (1.0 - s * (1.0 - f));
	if (i == 0) return vec3(v, t, p);
	if (i == 1) return vec3(q, v, p);
	if (i == 2) return vec3(p, v, t);
	if (i == 3) return vec3(p, q, v);
	if (i == 4) return vec3(t, p, v);
	return vec3(v, p, q);
}

bool id_before(uint hi_a, uint lo_a, uint hi_b, uint lo_b) { return hi_a < hi_b || (hi_a == hi_b && lo_a < lo_b); }
uint BEFORE;  // the first texel of the slot the picture before was made in
bool was_before(uint m, uint lo, uint hi) { uint o = (BEFORE + m) * IDT_WORDS; return id_before(IDTEX[o + IDT_HI], IDTEX[o + IDT_LO], hi, lo); }
bool CARRY;  // no step since the picture before: a bup found there takes its place before
vec2 place_before(uint d, uint k, uint lo, uint hi, vec2 here, uint slot) {
	if (SLOTHEAD[slot * SH_WORDS + SH_ROW] != d + 1u) return here;
	uint n = SLOTHEAD[slot * SH_WORDS + SH_COUNT], a = min(k, n), c = a, s = 1u;
	while (c < n && was_before(c, lo, hi)) { a = c + 1u; c = min(c + s, n); s <<= 1u; }
	uint b = min(c + 1u, n);
	while (a < b) {
		uint m = (a + b) >> 1u;
		if (was_before(m, lo, hi)) a = m + 1u; else b = m;
	}
	if (a >= n) return here;
	uint o = (BEFORE + a) * IDT_WORDS;
	if (IDTEX[o + IDT_LO] != lo || IDTEX[o + IDT_HI] != hi) return here;
	if (CARRY) return vec2(uintBitsToFloat(PREVXY[(BEFORE + a) * PV_WORDS]), uintBitsToFloat(PREVXY[(BEFORE + a) * PV_WORDS + 1u]));
	uvec4 px = PAYLOAD[BEFORE + a];
	return vec2(uintBitsToFloat(px[PL_X]), uintBitsToFloat(px[PL_Y]));
}

uint byte_of(float v) { return uint(clamp(v * 255.0 + 0.5, 0.0, 255.0)); }
void f(uint k) {
	uint d = uint(pcs.pa), room = uint(pcs.pb), slot = uint(pcs.pc), before = (uint(pcs.pd) / 8u) % 8u, o = slot * room + k;
	BEFORE = before * room;
	CARRY = uint(pcs.pd) >= 64u;
	if (k == 0u) { PICN[uint(pcs.pd) % 8u] = DS(d, DS_COUNT); SLOTHEAD[slot * SH_WORDS + SH_ROW] = d + 1u; SLOTHEAD[slot * SH_WORDS + SH_COUNT] = min(DS(d, DS_COUNT), room); }
	uvec4 px = uvec4(0u);
	uint lo = 0u, hi = 0u;
	vec2 was = vec2(0.0);
	if (k < DS(d, DS_COUNT)) {
		uint b = (DS(d, DS_START) + k) * RECORD_WORDS;
		lo = BUPS_U[b + R_ID_LO]; hi = BUPS_U[b + R_ID_HI];
		if (BUPS[b + R_PY] != -2.0) {
			px[PL_X] = floatBitsToUint(BUPS[b + R_X]);
			px[PL_Y] = floatBitsToUint(BUPS[b + R_Y]);
			px[PL_SHAPE] = packHalf2x16(vec2(BUPS[b + R_MASS] * P[P_MASS_UM], atan(BUPS[b + R_DY], BUPS[b + R_DX])));
			vec3 col = from_hsv(BUPS[b + R_HUE], BUPS[b + R_SAT], BUPS[b + R_VAL]);
			px[PL_COLOR] = (byte_of(col.r) << PL_RED_SHIFT) | (byte_of(col.g) << PL_GREEN_SHIFT) | (byte_of(col.b) << PL_BLUE_SHIFT);
			was = place_before(d, k, lo, hi, vec2(BUPS[b + R_X], BUPS[b + R_Y]), before);
		}
	}
	PAYLOAD[o] = px;
	IDTEX[o * IDT_WORDS + IDT_LO] = lo; IDTEX[o * IDT_WORDS + IDT_HI] = hi;
	PREVXY[o * PV_WORDS] = floatBitsToUint(was.x); PREVXY[o * PV_WORDS + 1u] = floatBitsToUint(was.y);
}
GRID_LOOP(f, min(((DS(uint(pcs.pa), DS_COUNT) + PAYLOAD_TEX_WIDTH - 1u) / PAYLOAD_TEX_WIDTH) * PAYLOAD_TEX_WIDTH, uint(pcs.pb)))
