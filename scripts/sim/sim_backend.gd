class_name SimBackend
extends RefCounted
## The seam between the game and whatever runs the simulation. Pure data and no-ops here, giving what a backend without an ability gives:
## the GPU backend, the CPU stub and the test doubles (`FakeSimBackend`, `FakeWorld`) override what they can do. WorldClient is the one
## caller; the views and the screens ask it, never the backend. Nothing here blocks except `shutdown` and `SimReply.wait`.

const LINEAGE_ALWAYS_DONE := 0x7fffffffffffffff  ## what `lineage_done` answers for a family tree that never runs behind


func can_simulate() -> bool:
	return false


func device_name() -> String:
	return ""


## `limits` is the pool's limits (a `PoolLimits`).
func start(_limits: RefCounted) -> void:
	pass


func submit(_cmd: SimCommand) -> void:
	pass


## The newest complete snapshot; an empty one before the first.
func latest() -> Snapshot:
	return Snapshot.new()


func shutdown() -> void:
	pass


## The main thread took snapshot `seq`: what it carried once is not carried again.
func ack(_seq: int) -> void:
	pass


## The main side used texture `index` of `kind`, holding publish `seq`, on its frame `frame` (WorldClient.texture_bound).
func texture_bound(_kind: String, _index: int, _frame: int, _seq: int) -> void:
	pass


## Whether the backend makes shared textures at all (`texture_handles` then gives their handles, once there are some).
func shares_textures() -> bool:
	return false


## kind -> {generation, handles (native, for texture_create_from_extension), width, height, format}: the shared textures as last made.
## Empty when there are none (not started, stopped, or a backend that shares none).
func texture_handles() -> Dictionary:
	return {}


## The family tree (a LineageStore); null when the backend keeps none.
func lineage() -> Object:
	return null


## How many of the family tree's steps are done (WorldClient.lineage_has compares it with a snapshot's ticket).
func lineage_done() -> int:
	return LINEAGE_ALWAYS_DONE


## What the backend reports of itself (the GPU backend's thread status, whose "ready" is true once the dishes can appear); empty when it has
## nothing to report.
func status() -> Dictionary:
	return {}
