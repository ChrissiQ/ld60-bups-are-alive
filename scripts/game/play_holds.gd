class_name PlayHolds
extends RefCounted
## The reasons the game is held that Space does not lift: the pipette's timer, the question about the old dish, the tour, the last
## dish left empty, the end of the game. Each is a named hold: it pauses the game, may lock it so that only a release resumes play (`locked`), and remembers
## whether the game was already paused when it began, which is what `release` can give back. `Game.resume_locked` is written here
## and nowhere else.
##
## A quiet hold (`hold_quietly`) is the wait for the simulation's answer to a pipette, an unfreeze or a save: the world stands
## still and the screen takes no input until the answer comes (a frame or a few), and nothing on screen changes: the game is not
## paused, so it is as it was the moment the answer is in.

## What `release` leaves the game as.
enum Then {
	STAY,  ## paused, as it is
	RESTORE,  ## as it was when the hold began (unless another hold still holds it)
	RESUME,  ## playing
}

var _game_ref: WeakRef  ## (the game holds this, so holding it back would keep both alive for good)
var _game: Game:
	get:
		return _game_ref.get_ref()
var _held := {}  ## name -> {"locked": bool, "was_paused": bool}
var _quiet := {}  ## name -> true, for each quiet hold


func _init(game: Game) -> void:
	_game_ref = weakref(game)


func has(name: StringName) -> bool:
	return _held.has(name) or _quiet.has(name)


## Pauses the game for `name` (nothing changes if it already holds).
func hold(name: StringName, locked := true) -> void:
	if _held.has(name):
		return
	_held[name] = {"locked": locked, "was_paused": _game.paused}
	_sync_lock()
	_game.set_paused(true)


## Keeps the world still and the screen's input off for `name`, with nothing shown (see the header).
func hold_quietly(name: StringName) -> void:
	if _quiet.has(name):
		return
	_quiet[name] = true
	_game.play_changed.emit()


## Whether a quiet hold keeps the world still.
func stills_world() -> bool:
	return not _quiet.is_empty()


## Lifts `name`'s hold (nothing changes if it does not hold; a quiet hold changes nothing but the world's stillness).
func release(name: StringName, then := Then.RESTORE) -> void:
	if _quiet.erase(name):
		_game.play_changed.emit()
		return
	if not _held.has(name):
		return
	var was_paused: bool = _held[name]["was_paused"]
	_held.erase(name)
	_sync_lock()
	match then:
		Then.RESTORE:
			if _held.is_empty():
				_game.set_paused(was_paused)
		Then.RESUME:
			_game.set_paused(false)


## Pauses the game again if something holds it and the player has resumed (a hold that does not lock, as the tour's).
func enforce() -> void:
	if not _held.is_empty() and not _game.paused:
		_game.set_paused(true)


func _sync_lock() -> void:
	var locked := false
	for entry: Dictionary in _held.values():
		locked = locked or entry["locked"]
	_game.resume_locked = locked
