class_name LayersPanel
extends PanelContainer
## What the dish shows, a row of small toggles in the top left corner above the readout, buttons like the toolbar's: the nutrient haze, the sources, the plankton, the
## husks, the bups, and the steering map and arc. Lit means shown. It only reports a choice (`layer_toggled`); the screen applies it to the dish.

signal layer_toggled(layer: DishView.Layer, shown: bool)

@onready var row: HBoxContainer = $Row
@onready var medium_button: Button = $Row/MediumButton
@onready var sources_button: Button = $Row/SourcesButton
@onready var plankton_button: Button = $Row/PlanktonButton
@onready var husks_button: Button = $Row/HusksButton
@onready var bups_button: Button = $Row/BupsButton
@onready var steering_button: Button = $Row/SteeringButton

var _buttons := {}  ## DishView.Layer -> its button


func _ready() -> void:
	_setup(medium_button, DishView.Layer.MEDIUM, "medium")
	_setup(sources_button, DishView.Layer.SOURCES, "sources")
	_setup(plankton_button, DishView.Layer.PLANKTON, "plankton")
	_setup(husks_button, DishView.Layer.HUSKS, "husks")
	_setup(bups_button, DishView.Layer.BUPS, "bups")
	_setup(steering_button, DishView.Layer.STEERING, "steering")
	_apply_keys()
	KeyBindings.listen(_apply_keys)


func _exit_tree() -> void:
	KeyBindings.unlisten(_apply_keys)


## Lights the buttons to match what the dish shows (without reporting it back).
func sync_from(view: DishView) -> void:
	for layer: DishView.Layer in _buttons:
		_buttons[layer].set_pressed_no_signal(view.layer_shown(layer))
	husks_button.visible = view.dish.has_husks()  # (a dish without husks has nothing for the layer to show)


func _setup(button: Button, layer: DishView.Layer, key_name: String) -> void:
	button.toggle_mode = true
	button.button_pressed = true
	button.focus_mode = Control.FOCUS_NONE
	button.shortcut_in_tooltip = false
	button.set_meta("action", "layer_" + key_name)
	button.set_meta("name", key_name)
	button.toggled.connect(func(on: bool) -> void: layer_toggled.emit(layer, on))
	_buttons[layer] = button


## Each button's tooltip from the keys as they are now (also after the player changes one). The keys themselves are not button shortcuts: a shortcut does not
## reach a button that is hidden, and the top bar hides these buttons on a small window while their keys go on (`toggle_for_key`).
func _apply_keys() -> void:
	for button: Button in _buttons.values():
		var action: String = button.get_meta("action")
		button.tooltip_text = Strings.t("toolbar.tip", [Strings.t("layers." + (button.get_meta("name") as String)), KeyBindings.label(action)])


## Flips the layer whose key this is; returns whether there was one. The husks' key does nothing in a dish without husks (its button is not offered).
func toggle_for_key(event: InputEventKey) -> bool:
	for button: Button in _buttons.values():
		if KeyBindings.matches(button.get_meta("action"), event):
			if button.get_meta("name") != "husks" or husks_button.visible:
				button.button_pressed = not button.button_pressed
			return true
	return false
