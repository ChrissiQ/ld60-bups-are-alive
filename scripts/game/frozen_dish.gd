class_name FrozenDish
extends RefCounted
## A dish in the freezer. It is in no world and does not advance; what it was is its blob, which the simulation answers with a frame or more after the
## freeze was asked (until then it is freezing: it cannot be unfrozen, and there is little to tell of it). A running dish of a save is also represented by
## one while Continue tries to put it back; it joins the freezer if that attempt is refused.

var number := 0  ## the dish's world number: the family tree keeps what it holds for the dish under it
var label := 0  ## the number it is shown by, held while it is frozen
var time := 0.0  ## when it was frozen, on the game's clock
var saved_at := NAN  ## the moment its blob was taken at, on the game's clock, for a dish a load put in the freezer (NAN: frozen in this run, see `taken_at`)
var host := {}  ## what is kept with the dish and not in the world: its history, watch list and the nutrient dropped in (`Dish.host_part`)
var bups := 0
var picture: Texture2D = null  ## its tile as it was in the strip (null: it had none)
var reply: SimReply = null  ## the freeze's: its value is the blob (null: the world runs no dishes)
var thawing := false  ## it is being put back, and leaves the freezer when a snapshot shows it


## Whether it is still on its way out of the world.
func is_freezing() -> bool:
	return reply != null and not reply.is_done()


## The dish as the simulation gave it (null: not yet, or it could not be frozen).
func blob() -> DishBlob:
	return reply.value() if reply != null else null


## The moment its blob was taken at, on the clock of the game that began at `began`: as saved, else from the blob's own world time.
func taken_at(began: float) -> float:
	return saved_at if is_finite(saved_at) else float(blob().world.get("time", 0.0)) - began
