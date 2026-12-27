class_name Plankton
extends RefCounted
## A plankton cell: it does nothing but float, and at some point it bursts and its contents become nutrient in
## the medium (the way phytoplankton lyse, leaving a short-lived cloud of nutrient that bacteria can swim to).

var id := -1  ## its id in its dish's world, which the dish's picture of it is kept under while it floats
var pos: Vector2  ## relative to the dish centre, like the bups
var born_at: float  ## simulation time (s) at which it appeared
var burst_at: float  ## simulation time (s) at which it bursts (the player is not told)
var units: float  ## nutrient released when it does
var shape: float  ## makes each one's outline a little different
var outline: PackedVector2Array  ## that outline for a radius of 1, closed (the last point repeats the first): one of OUTLINES, the nearest to its shape

const UNITS := 300.0  ## nutrient a plankton releases when it bursts [choice: a patch a few minutes of chemotaxis can use; see DishView.SUGGESTED_BLOOM_DENSITY]
const PATCH_RADIUS := 250.0  ## µm the released nutrient starts out spread over (a lysed cell's cloud; @Stocker2008 made patches 300 µm wide in a microchannel)
const MEAN_LIFE := 3600.0  ## s a plankton floats on average before bursting [choice: lysis timing is random; no measured scale]
const LIFE_SPREAD := 0.5  ## each one bursts at a random time from this share below to this share above the mean life, so the nutrient keeps coming
const DRAW_RADIUS := 40.0  ## µm: about a small diatom
const MAX_FLOATING := 200000  ## the most floating at once, a bound on what the dish unpacks to draw and what a save holds: past it the bloom adds none (a plankton floats about an hour, so a bloom floats its rate per mm² a day times the dish's area in mm², over 24; a big dish at a high bloom reaches this)
const BURST_CHECK_SECONDS := 60.0  ## how often the plankton are looked over for ones that have burst (sim seconds): with thousands floating that is most of what they cost, and a minute is nothing against the hour they float

const VARIANTS := 32  ## how many different outlines there are (the shape is rounded to one of them: they are too alike to tell apart, and thousands of plankton share them rather than each building its own)
static var OUTLINES: Array[PackedVector2Array] = _make_outlines()


func _init(p_pos: Vector2, p_born_at: float, p_burst_at: float, p_units: float, p_shape: float) -> void:
	pos = p_pos
	born_at = p_born_at
	burst_at = p_burst_at
	units = p_units
	shape = p_shape
	outline = OUTLINES[int(fposmod(shape, TAU) / TAU * VARIANTS) % VARIANTS]


static func _make_outlines() -> Array[PackedVector2Array]:
	var made: Array[PackedVector2Array] = []
	for variant in VARIANTS:
		var phase := TAU * (variant + 0.5) / VARIANTS
		var line := PackedVector2Array()
		for k in 17:
			var a := TAU * k / 16.0
			var wobble := 1.0 + 0.16 * sin(2.0 * a + phase) + 0.1 * sin(3.0 * a + 2.0 * phase)
			line.append(Vector2.from_angle(a) * wobble)
		made.append(line)
	return made
