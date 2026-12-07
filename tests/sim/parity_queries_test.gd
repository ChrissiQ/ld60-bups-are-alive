extends SceneTree
## The medium's readout under the pointer on the real pool: the fixture state (tools/gpu/golden/parity) as a dish of the game's world
## (ParityGame.fixture_dish), paused; the readout read as the select tool's Background mode reads it (Dish.nutrient_at, whose point the dish
## asks the world after). Windowed only. On macOS:
##   tools/run_windowed.sh <out> -- --path . --rendering-driver metal --position 6000,6000 -s tests/sim/parity_queries_test.gd
##
## Expected values [derived unless marked]:
## L  The pool holds the fixture word for word.
## Q  At the fixture's 50 medium points (medium_points.txt): Dish.nutrient_at's concentration is the fixture's within 1e-4 relative (the
##    bound; the probe sums the grid's bilinear read and the clouds in float32 where the fixture was computed in doubles: the difference
##    measured 1e-5). The gradient comes from the fixture's recorded slopes no longer (they are the stepped reader's, which the pool
##    replaced): this test mirrors the read at the point in doubles — the grid's part by the reader's rule (a central difference at each of
##    the quad's four squares divided by the true distance, one-sided where a neighbour is off the grid or has no owner, blended by the
##    bilinear weights, over the masked squares: a grid square whose centre is in the dish holds its own value, a rim grid square holds its nearest inside
##    neighbour's, a grid square with none holds 0, as DishGrid and the snapshot do) and the clouds' part as their entries hold it (reach from
##    peak and cut, the Gaussian and its gradient) — and compares per component within 1e-4 relative. Where the mirror's part is exactly
##    0 (a flat neighbourhood with no cloud reaching) the answer must be exactly 0 too.
## Paused, each point's answer is waited for with ParityGame.answer_now.

var g: ParityGame


func _initialize() -> void:
	_run()


func _run() -> void:
	g = ParityGame.start(self, "parity_queries_test")
	if g == null:
		return
	if not await g.world_ready():
		TestUtil.show(false, "the world's device was made")
		TestUtil.finish(self, "OK parity_queries_test")
		return
	g.place = Vector2.ZERO
	var made: Array = await g.fixture_dish(1)
	var dish: Dish = made[0]
	TestUtil.show(made[1] == "", "L the pool holds the fixture word for word%s" % ("" if made[1] == "" else ": " + made[1]))
	g.look_at(dish, 0.25)
	var conc: PackedFloat32Array = ParityGame.gz("state_field_conc.bin.gz").to_float32_array()
	var puffs: PackedFloat32Array = ParityGame.gz("state_field_puffs.bin.gz").to_float32_array()
	var grid := DishGrid.make(ParityGame.FIXTURE_RADIUS, StartConditions.MIN_NUTRIENT_RESOLUTION, 0.0, 0)
	var eff: Array = []
	for i in grid.n * grid.n:
		eff.append(float(conc[grid.owner[i]]) if grid.owner[i] >= 0 else 0.0)
	var re := RegEx.create_from_string("point (Vector2\\([^)]*\\)) read (Vector3\\([^)]*\\))")
	var points := 0
	var right := 0
	var worst_c := 0.0
	var worst_g := 0.0
	for line in ParityGame.text("medium_points.txt").split("\n"):
		var m := re.search(line)
		if m == null:
			continue
		points += 1
		var p: Vector2 = str_to_var(m.get_string(1))
		var rec: Vector3 = str_to_var(m.get_string(2))
		dish.nutrient_at(g.place + p)
		await g.answer_now()
		var got := dish.nutrient_at(g.place + p)
		var c := float(got["concentration"])
		var wg := _read_grid(eff, grid.owner, grid.n, p) + _read_clouds(puffs, p)
		var gv: Vector2 = got["gradient"]
		var off_c := absf(c - rec.x) / maxf(absf(rec.x), 1e-30)
		var off_g := maxf(_off(gv.x, wg.x), _off(gv.y, wg.y))
		worst_c = maxf(worst_c, off_c)
		worst_g = maxf(worst_g, off_g)
		if off_c <= 1e-4 and off_g <= 1e-4:
			right += 1
		elif points - right <= 5:
			print("     point %s: concentration %s (the fixture %s), gradient %s (the mirror %s)" % [p, c, rec.x, got["gradient"], wg])
	TestUtil.show(points == 50 and right == 50, "Q the readout at the fixture's %d points: %d within bounds; concentration off by at most %s relative, the gradient by %s" % [points, right, String.num_scientific(worst_c), String.num_scientific(worst_g)])
	TestUtil.finish(self, "OK parity_queries_test")


## Relative difference; exact 0 against exactly 0 (an answer that is not 0 where the field is flat fails).
static func _off(got: float, want: float) -> float:
	if want == 0.0:
		return 0.0 if got == 0.0 else INF
	return absf(got - want) / absf(want)


## The grid's read at p by the reader's rule: bilinear on the masked squares, the concentration of the squares and the gradient of each grid square
## (_square_gradient) blended alike.
static func _read_grid(eff: Array, owner: PackedInt32Array, n: int, p: Vector2) -> Vector2:
	var R := ParityGame.FIXTURE_RADIUS
	var sp := 2.0 * R / n
	var fx := clampf((p.x + R) / sp - 0.5, 0.0, float(n) - 1.001)
	var fy := clampf((p.y + R) / sp - 0.5, 0.0, float(n) - 1.001)
	var x0 := int(fx)
	var y0 := int(fy)
	var tx := fx - float(x0)
	var ty := fy - float(y0)
	var g00 := _square_gradient(eff, owner, n, sp, x0, y0)
	var g10 := _square_gradient(eff, owner, n, sp, x0 + 1, y0)
	var g01 := _square_gradient(eff, owner, n, sp, x0, y0 + 1)
	var g11 := _square_gradient(eff, owner, n, sp, x0 + 1, y0 + 1)
	var gtop := g00[0] + (g10[0] - g00[0]) * tx
	var gbot := g01[0] + (g11[0] - g01[0]) * tx
	var gleft := g00[1] + (g01[1] - g00[1]) * ty
	var gright := g10[1] + (g11[1] - g10[1]) * ty
	return Vector2(gtop + (gbot - gtop) * ty, gleft + (gright - gleft) * tx)


## A grid square's central differences by the reader's rule: a neighbour counts only if it is in the grid and has an owner, else the grid square itself
## stands in (one-sided); a grid square with no owner, or with neither neighbour on an axis, has none on it. In doubles: [gx, gy].
static func _square_gradient(eff: Array, owner: PackedInt32Array, n: int, sp: float, x: int, y: int) -> PackedFloat64Array:
	var i := y * n + x
	if owner[i] < 0:
		return PackedFloat64Array([0.0, 0.0])
	var xm := x - 1 if x > 0 and owner[i - 1] >= 0 else x
	var xp := x + 1 if x < n - 1 and owner[i + 1] >= 0 else x
	var ym := y - 1 if y > 0 and owner[i - n] >= 0 else y
	var yp := y + 1 if y < n - 1 and owner[i + n] >= 0 else y
	var gx := (float(eff[y * n + xp]) - float(eff[y * n + xm])) / (float(xp - xm) * sp) if xp > xm else 0.0
	var gy := (float(eff[yp * n + x]) - float(eff[ym * n + x])) / (float(yp - ym) * sp) if yp > ym else 0.0
	return PackedFloat64Array([gx, gy])


## The clouds' read at p: every cloud of the fixture whose reach covers p (peak and cut as `pool_bin_count` weighs them), in slot order.
static func _read_clouds(puffs: PackedFloat32Array, p: Vector2) -> Vector2:
	var out := Vector2.ZERO
	for k in puffs.size() / 5:
		var o := k * 5
		var mass := float(puffs[o + 2])
		var v := float(puffs[o + 3])
		var peak := mass / (TAU * v)
		var cut := maxf(Medium.CLOUD_CUT * float(puffs[o + 4]) * Bup.DETECTION_FLOOR, 1e-30)
		if peak <= cut:
			continue
		var reach2 := 2.0 * v * log(peak / cut)
		var dx := p.x - float(puffs[o])
		var dy := p.y - float(puffs[o + 1])
		var r2 := dx * dx + dy * dy
		if r2 > reach2:
			continue
		var ci := mass / (TAU * v) * exp(-r2 * 0.5 / v)
		out.x -= ci * dx / v
		out.y -= ci * dy / v
	return out
