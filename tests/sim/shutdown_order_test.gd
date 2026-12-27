extends SceneTree
## The order the simulation stops in: the main device's views let go of their imports of the simulation's shared textures before the
## simulation frees them (ViewRenderer's header, `GpuSimBackend.shutdown`). An import used after its texture is freed is a use of freed
## memory: on Direct3D 12 the driver crashes in the main device's next submit or at its teardown. Windowed only.
##
## Expected values [derived from the rule]: a dish in the main view draws from imports of the payload's textures (T1, shared-texture
## drivers only: with the byte handover (ViewRenderer.cpu_handover) the simulation shares none and the rest holds trivially); after
## `SimService.shutdown` the view holds no import of any kind (T2), the backend hands out no handle (T3), so the publish the dish
## showed gets none either (T4), and frames that go on drawing the dish import nothing again (T5).

func _initialize() -> void:
	_run()


func _run() -> void:
	var g := ParityGame.start(self, "shutdown_order_test")
	if g == null:
		return
	if not await g.world_ready():
		TestUtil.show(false, "the world's device was made")
		TestUtil.finish(self, "OK shutdown_order_test")
		return
	var a: DishView = await g.add(_spec())
	g.look_at(a, 0.5)
	TestUtil.show(await g.wait_picture(a), "the dish's picture is drawn")
	var shared := not ViewRenderer.cpu_handover()
	var backend: GpuSimBackend = g.world.backend
	var view: ViewRenderer = a.drawing.view
	var shown := g.world.shown_payload()
	var index := shown.texture_index
	if shared:
		TestUtil.show(_imports(view, index) > 0, "T1 the view holds imports of the simulation's textures (%d)" % _imports(view, index))
		TestUtil.show(DishDrawing._with_handles(shown, backend.texture_handles()) != null, "T1 the backend gives the shown publish's handles")
	root.get_node("SimService").shutdown()
	TestUtil.show(_imports(view, index) == 0, "T2 the view holds no import after the simulation stopped (%d)" % _imports(view, index))
	TestUtil.show(backend.texture_handles().is_empty(), "T3 the stopped backend hands out no handle")
	TestUtil.show(DishDrawing._with_handles(shown, backend.texture_handles()) == null or not shared, "T4 the shown publish gets no handles after it")
	await g.run_frames(10, 1.0, false)
	TestUtil.show(_imports(view, index) == 0, "T5 frames after the stop import nothing again (%d)" % _imports(view, index))
	TestUtil.finish(self, "OK shutdown_order_test")


## The imports the view holds of texture `index` of each kind (none on the byte handover: its textures are the view's own).
func _imports(view: ViewRenderer, index: int) -> int:
	var n := 0
	if ViewRenderer.cpu_handover():
		return n
	for kind in ViewRenderer.KINDS:
		if view.imported_texture(kind, index).is_valid():
			n += 1
	return n


static func _spec() -> DishSpec:
	var s := Scenario.small(40, 3000.0).seed(11)
	var spec := DishSpec.new()
	spec.number = 1
	spec.radius = s.radius
	spec.nutrient_resolution = s.nutrient_resolution
	spec.bup_limit = s.bup_limit
	spec.seed = s.seed_value
	spec.nutrient_density = s.nutrient_density
	spec.founders = s.founder_records(1)
	return spec
