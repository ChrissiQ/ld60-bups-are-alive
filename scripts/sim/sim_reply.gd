class_name SimReply
extends RefCounted
## What a command that answers later hands back: a flag, a value and an error, behind a mutex so the thread that completes it and the
## one that polls it never see half of it. The main thread polls `is_done` each frame; leaving a game may wait for a pipette with
## `wait_for`, and the quit save calls `wait` for its own save.

var new_dish := -1  ## a pipette's: the handle its new dish has once it is made (WorldClient.pipette), known before the answer; the main thread's alone

var _mutex := Mutex.new()
var _done := false
var _value: Variant = null
var _error := ""


func is_done() -> bool:
	_mutex.lock()
	var d := _done
	_mutex.unlock()
	return d


## The value, or null before it is done (or when it failed).
func value() -> Variant:
	_mutex.lock()
	var v: Variant = _value
	_mutex.unlock()
	return v


## The failure's words, or "" (not done, or done well).
func error() -> String:
	_mutex.lock()
	var e := _error
	_mutex.unlock()
	return e


## Completes it once; a second call changes nothing.
func complete(p_value: Variant = null, p_error := "") -> void:
	_mutex.lock()
	if not _done:
		_value = p_value
		_error = p_error
		_done = true
	_mutex.unlock()


## Waits at most `msec` for the reply. True once it is done; false when the limit passes first. The value and error stay available.
func wait_for(msec: int) -> bool:
	var until := Time.get_ticks_msec() + maxi(msec, 0)
	while not is_done():
		if Time.get_ticks_msec() >= until:
			return false
		OS.delay_usec(200)
	return true


## Blocks until it is done, then gives the value. Only the save on leaving may call it.
func wait() -> Variant:
	while not is_done():
		OS.delay_usec(200)
	return value()
