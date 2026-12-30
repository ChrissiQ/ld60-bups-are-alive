extends SceneTree
## Run: godot --headless --path . -s tests/save_failure_test.gd
## A failed save on the game screen over FakeWorld: the three answers of the leave dialog, retry, a second close request while it is open,
## and the window's close-request route in goal and free mode. The test leave callable records the action instead of changing scenes or quitting.

const SCRATCH := "user://save_failure_test_save.json"


func _initialize() -> void:
	_run()


func _run() -> void:
	SimConstants.apply()
	await _dialog_and_close()
	await _competing_dialogs()
	await _pipette_dialog()
	await _quit_setting()
	SaveGame.delete(SCRATCH)
	TestUtil.finish(self, "OK save_failure_test")


## The failed-save dialog and the one leave route shared by the menu and the window.
func _dialog_and_close() -> void:
	SaveGame.delete(SCRATCH)
	var fake := TestUtil.use_fake_world(self)
	Session.mode = Session.Mode.GOALS
	Session.load_requested = false
	var m: Node = load(Scenes.GAME).instantiate()
	m.save_path = SCRATCH
	var requests: Array[int] = [0]
	var left: Array[bool] = []
	m.leave_request = func(_then: Callable) -> void:
		requests[0] += 1
		m._leave(func() -> void: left.append(true))
	root.add_child(m)
	for i in 3:
		await process_frame
	TestUtil.check(not root.get_tree().auto_accept_quit, "a goal game turns automatic window closing off")
	TestUtil.check(m.game.save() == Game.Saved.WRITTEN, "the screen has a good save before the failure")
	fake.fail_save = true
	m._quit_to_menu()
	TestUtil.check(m.save_failed_dialog.visible and requests[0] == 1 and left.is_empty(), "a failed save opens the dialog instead of leaving")
	TestUtil.check(m.save_failed_dialog.dialog_text == Strings.t("hud.save_failed_text") and not m.save_failed_dialog.dialog_close_on_escape, "the dialog says what happened and does not close on Escape")
	m._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	TestUtil.check(requests[0] == 1 and m.save_failed_dialog.visible, "a second close request while the dialog is open does nothing")

	# Stay is the cancel button; it keeps the game and does not call the requested action. A canceled dialog also lets a later leave through.
	m.save_failed_dialog.canceled.emit()
	TestUtil.check(not m.save_failed_dialog.visible and not m._save_failed_open and requests[0] == 1 and left.is_empty(), "Stay closes the dialog and keeps the game")
	m._leave(func() -> void: left.append(true))
	TestUtil.check(m.save_failed_dialog.visible, "a canceled failed-save dialog does not block a later leave")
	m._save_stay_button.pressed.emit()
	TestUtil.check(not m.save_failed_dialog.visible and not m._save_failed_open, "Stay also closes a dialog reopened after cancellation")

	# Try again runs the leave again. It fails while the fake fails, then succeeds when the fake is repaired.
	m._quit_to_menu()
	var save_calls := fake.calls_of(SimCommand.SaveAll).size()
	m.save_failed_dialog.confirmed.emit()
	TestUtil.check(m.save_failed_dialog.visible and requests[0] == 2 and left.is_empty() and fake.calls_of(SimCommand.SaveAll).size() == save_calls + 1, "Try again runs the save and leave again, and a second failure keeps the dialog up")
	fake.fail_save = false
	m.save_failed_dialog.confirmed.emit()
	TestUtil.check(not m.save_failed_dialog.visible and left.size() == 1 and requests[0] == 2, "Try again leaves through the requested action once the save works")

	# Leave without saving calls that action, but does not write another save.
	fake.fail_save = true
	m._quit_to_menu()
	save_calls = fake.calls_of(SimCommand.SaveAll).size()
	m.save_failed_dialog.custom_action.emit(&"leave")
	TestUtil.check(not m.save_failed_dialog.visible and left.size() == 2 and requests[0] == 3 and fake.calls_of(SimCommand.SaveAll).size() == save_calls, "Leave without saving calls the requested action without another save")

	# The window's cross uses the same route and saves before its requested quit action.
	fake.fail_save = false
	m._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	TestUtil.check(requests[0] == 4 and left.size() == 3 and not m.save_failed_dialog.visible, "the window close request saves and uses the same leave route")
	m.queue_free()
	await process_frame
	await process_frame
	TestUtil.check(root.get_tree().auto_accept_quit, "leaving the goal screen turns automatic window closing back on")


## A failed close-save replaces either kind of competing question, without leaving another exclusive dialog open.
func _competing_dialogs() -> void:
	for kind: String in ["trash", "memory"]:
		SaveGame.delete(SCRATCH)
		var fake := TestUtil.use_fake_world(self)
		Session.mode = Session.Mode.GOALS
		Session.load_requested = false
		var m: Node = load(Scenes.GAME).instantiate()
		m.save_path = SCRATCH
		root.add_child(m)
		for i in 3:
			await process_frame
		fake.fail_save = true
		var dialog: AcceptDialog = m.trash_dialog if kind == "trash" else m.memory_notice
		dialog.popup_centered()
		m._entry_to_trash = FrozenDish.new()
		m._leave(func() -> void: pass)
		TestUtil.check(m.save_failed_dialog.visible and not dialog.visible and m._entry_to_trash == null, "the failed-save dialog replaces the %s dialog" % kind)
		m.queue_free()
		await process_frame
		await process_frame


## A pipette's question is already up when leaving's save fails. Stay leaves that question in place, beneath the failed-save dialog.
func _pipette_dialog() -> void:
	SaveGame.delete(SCRATCH)
	var fake := TestUtil.use_fake_world(self)
	Session.mode = Session.Mode.GOALS
	Session.load_requested = false
	var m: Node = load(Scenes.GAME).instantiate()
	m.save_path = SCRATCH
	root.add_child(m)
	for i in 3:
		await process_frame
	m.game.tracker.index = m.game.tracker.goals.size()
	m._sync_unlocks()
	var source: Dish = m.game.dishes[0]
	fake.add_bups(source.handle, [Vector2(250.0, 250.0), Vector2(-250.0, -250.0)])
	for i in 3:
		await process_frame
	fake.reply_frames = 0
	fake.fail_save = true
	m.game.pipette(source, Vector2(250.0, 250.0), 1.0)
	var left: Array[bool] = []
	m._leave(func() -> void: left.append(true))
	TestUtil.check(m.save_failed_dialog.visible and not m.old_dish_dialog.visible and m.game.old_dish != null and left.is_empty(), "the failed-save dialog comes in front of the pipette's old-dish question")
	m._save_stay_button.pressed.emit()
	for i in 3:
		await process_frame
	TestUtil.check(not m.save_failed_dialog.visible and m.old_dish_dialog.visible and m.game.old_dish != null and left.is_empty(), "Stay brings the old-dish question back without leaving")
	m._answer_old_dish("keep")
	fake.fail_save = false
	m.queue_free()
	await process_frame
	await process_frame


## Free mode keeps automatic closing on, and its close notification does not call the leave route itself.
func _quit_setting() -> void:
	var fake := TestUtil.use_fake_world(self)
	fake.fail_save = false
	var m: Node = TestUtil.game_screen(self, TestUtil.small_start())
	await process_frame
	TestUtil.check(root.get_tree().auto_accept_quit, "free mode keeps automatic window closing on")
	var requests: Array[int] = [0]
	m.leave_request = func(_then: Callable) -> void:
		requests[0] += 1
	m._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	TestUtil.check(requests[0] == 0, "a free-mode close notification does not quit by itself")
	m.queue_free()
	await process_frame
	await process_frame
	TestUtil.check(root.get_tree().auto_accept_quit, "leaving the free screen leaves automatic window closing on")
