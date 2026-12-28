extends SceneTree
## Run: godot --headless --path . -s tests/bup_gauges_test.gd
## Checks the two bars of a bup's panel (BupGauges, GaugeBar) from the figures they are given: the lengths, ticks and marks (derived below from the figures), the tone that says how
## the bup stands, and the grey of a dead bup. The bars read only an info dictionary, so no simulation is involved.
## Constants the expectations come from: Bup.FLOOR_PER_MASS = 5/12, so a floor of 2.5 at a mass of 6; food-limited at or below 1.25 x the floor (3.125), starving below 0.5 x the floor (1.25) with starvation off and below the floor with it on,
## Biology.STARVE_MIN_MASS_SHARE = 0.25.


func _info(mass: float, energy: float) -> Dictionary:
	return {"mass": mass, "birth_mass": 4.0, "div_mass": 8.0, "energy": energy, "max_energy": 40.0}


func _initialize() -> void:
	var g := BupGauges.new()
	root.add_child(g)
	await process_frame
	var mass_bar: GaugeBar = g._mass_bar
	var reserve_bar: GaugeBar = g._reserve_bar

	# A healthy bup, mass 6 of 8 (born at 4), reserve 20 of 40. Derived: mass fill 6/8 = 0.75, birth tick 4/8 = 0.5; reserve fill 20/40 = 0.5, floor tick and band 2.5/40 = 0.0625.
	g.show_bup(_info(6.0, 20.0), false, true)
	TestUtil.check(mass_bar.kind == GaugeBar.Kind.MASS and is_equal_approx(mass_bar.fraction, 0.75) and mass_bar.ticks.size() == 1 and is_equal_approx(mass_bar.ticks[0], 0.5), "the mass bar is the body's length, with a tick at the birth mass (%.3f, %s)" % [mass_bar.fraction, mass_bar.ticks])
	TestUtil.check(mass_bar.mark < 0.0 and mass_bar.tone == GaugeBar.Tone.NORMAL, "no death mark without starvation, and the normal tone")
	TestUtil.check(g._mass_value.text == "6.0", "the mass bar's number is the mass, one decimal ('%s')" % g._mass_value.text)
	TestUtil.check(reserve_bar.kind == GaugeBar.Kind.RESERVE and is_equal_approx(reserve_bar.fraction, 0.5) and is_equal_approx(reserve_bar.band, 0.0625) and is_equal_approx(reserve_bar.ticks[0], 0.0625), "the reserve bar's track is what the body can hold, with the floor as tick and band (%.3f, %.4f)" % [reserve_bar.fraction, reserve_bar.band])
	TestUtil.check(reserve_bar.tone == GaugeBar.Tone.NORMAL and g._reserve_value.text == "20" and g._reserve_state.text == "", "a well-fed bup: green, its number, no word ('%s')" % g._reserve_state.text)

	# The fill never leaves the track: mass 20 of 8 is a full bar.
	g.show_bup(_info(20.0, 400.0), false, true)
	TestUtil.check(mass_bar.fraction == 1.0 and reserve_bar.fraction == 1.0, "a fill is clamped to its track")

	# Food-limited: derived, 3 <= 3.125 and not starving (3 >= 1.25).
	g.show_bup(_info(6.0, 3.0), false, true)
	TestUtil.check(reserve_bar.tone == GaugeBar.Tone.LIMITED and g._reserve_state.text == Strings.t("gauges.food_limited") and g._reserve_state.theme_type_variation == &"StatLimited" and mass_bar.tone == GaugeBar.Tone.NORMAL, "a reserve at the floor is amber and says food-limited; the mass bar stays normal")

	# Just above the band: 3.5 > 3.125 is green.
	g.show_bup(_info(6.0, 3.5), false, true)
	TestUtil.check(reserve_bar.tone == GaugeBar.Tone.NORMAL and g._reserve_state.text == "", "above 1.25 x the floor the reserve is green")

	# Starving by reserve with no starvation option: derived, 1 < 1.25.
	g.show_bup(_info(6.0, 1.0), false, true)
	TestUtil.check(reserve_bar.tone == GaugeBar.Tone.STARVING and mass_bar.tone == GaugeBar.Tone.STARVING and g._reserve_state.text == Strings.t("gauges.starving") and g._reserve_state.theme_type_variation == &"StatStarving" and mass_bar.mark < 0.0, "far below the floor is red and says starving, with no death mark on the mass bar")

	# Starvation on and mass below the birth mass: starving; the red tick is at 0.25 x 4 / 8 = 0.125.
	g.show_bup(_info(3.0, 20.0), true, true)
	TestUtil.check(mass_bar.tone == GaugeBar.Tone.STARVING and reserve_bar.tone == GaugeBar.Tone.STARVING and is_equal_approx(mass_bar.mark, 0.125) and is_equal_approx(mass_bar.fraction, 0.375), "with starvation on, a bup below its birth mass is starving and the mass bar has its red tick at 0.125 (mark %.3f)" % mass_bar.mark)
	g.show_bup(_info(6.0, 20.0), true, true)
	TestUtil.check(mass_bar.tone == GaugeBar.Tone.NORMAL and is_equal_approx(mass_bar.mark, 0.125), "...and a bup at or above its birth mass is not, though the tick stays")

	# Starvation on, a body still over its birth mass: starving as soon as the reserve is under the floor (2.4 < 2.5), food-limited at it, where growth leaves it.
	g.show_bup(_info(6.0, 2.4), true, true)
	TestUtil.check(reserve_bar.tone == GaugeBar.Tone.STARVING and g._reserve_state.text == Strings.t("gauges.starving"), "with starvation on, a reserve under the floor is starving whatever the mass")
	g.show_bup(_info(6.0, 2.5), true, true)
	TestUtil.check(reserve_bar.tone == GaugeBar.Tone.LIMITED, "...and one at the floor is food-limited")
	g.show_bup(_info(6.0, 2.4), false, true)
	TestUtil.check(reserve_bar.tone == GaugeBar.Tone.LIMITED, "...as one just under it is with no starvation option")

	# The floor goes with the mass: the same reserve of 2.4 is over the floor of a bup of mass 4 (1.67, and 1.25 x that is 2.08), which was born at 4.
	g.show_bup(_info(4.0, 2.4), true, true)
	TestUtil.check(reserve_bar.tone == GaugeBar.Tone.NORMAL and is_equal_approx(reserve_bar.band, 5.0 / 12.0 * 4.0 / 40.0), "a lighter bup has a lower floor (band %.4f)" % reserve_bar.band)

	# A dead bup: grey, no word, the figures as they were (its mass, below its birth mass, would be starving if it were alive).
	g.show_bup(_info(3.0, 2.0), true, false)
	TestUtil.check(mass_bar.tone == GaugeBar.Tone.DEAD and reserve_bar.tone == GaugeBar.Tone.DEAD and g._reserve_state.text == "" and g._mass_value.text == "3.0" and g._reserve_value.text == "2", "a dead bup's bars are grey, with the numbers it died with")

	# A record that can hold no reserve but has a mass: the floor's share of the track is far past its end, and stands at the end. Nothing of a bar is outside its track.
	g.show_bup({"mass": 6.0, "birth_mass": 0.0, "div_mass": 0.0, "energy": 0.0, "max_energy": 0.0}, false, true)
	TestUtil.check(reserve_bar.band == 1.0 and reserve_bar.ticks[0] == 1.0 and mass_bar.ticks[0] <= 1.0, "a band and a tick never pass the end of the track (band %s, tick %s)" % [reserve_bar.band, reserve_bar.ticks])

	# A living bup whose figures are not known yet: empty tracks, no numbers, no word.
	g.show_bup(_info(6.0, 2.0), true, true)
	g.show_waiting()
	var empty := mass_bar.fraction == 0.0 and reserve_bar.fraction == 0.0 and mass_bar.ticks.is_empty() and reserve_bar.ticks.is_empty() and mass_bar.mark < 0.0 and reserve_bar.band == 0.0
	TestUtil.check(empty and mass_bar.tone == GaugeBar.Tone.NORMAL and g._mass_value.text == "" and g._reserve_value.text == "" and g._reserve_state.text == "", "a bup that is waiting for its figures has empty bars and no numbers")

	g.free()
	TestUtil.finish(self, "BUP GAUGES TESTS OK")
