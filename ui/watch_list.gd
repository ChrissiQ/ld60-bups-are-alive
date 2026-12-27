class_name WatchList
extends VBoxContainer
## The bups the player is watching (see DishView.watch_bup), in a scrolling list, youngest bup first and oldest last: each with its colour and its name
## (grey once it has died). Clicking one asks for it to be opened in the inspect panel (`bup_chosen`); the cross at
## its end takes it off the list. It says "nothing yet" while the list is empty. The list is rebuilt when it changes, and otherwise only the names and who is
## alive are looked at again, twice a second. This is only what is inside the tray's "Watching" section: the section itself is a plain TraySection of the screen's scene,
## the same as every other (it holds this as its content, so nothing here can make it differ from them).

const CLOSE_ICON := preload("res://icons/close.svg")

signal bup_chosen(dish: DishView, id: int)

const LOOK_AGAIN_MSEC := 500
const SCROLL_MAX_HEIGHT := 150.0  ## the most the list takes before it scrolls

@onready var scroll: ScrollContainer = $Scroll
@onready var entries: VBoxContainer = $Scroll/Entries
@onready var empty_note: Label = $Empty  ## what it says while nothing is watched

var numbers := {}  ## DishView -> its number (the screen's own record, shared)
var dishes: Array[DishView] = []  ## every dish: the list is one for all of them (a bup the pipette moved is followed to its new dish)
var _version := -1  ## what this was built from: the dishes and each one's watch_version (as a number)
var _entries_list: Array = []  ## [dish, id] for each entry, youngest first
var _looked_msec := 0
var _stamp: Array = []  ## the dishes' count and DishView.watch_epoch when the dishes were last looked at
var _count := 0  ## bups watched, as of then
var _buttons := {}  ## [dish, bup id] -> its button, for the second look
var _waiting := false  ## a watched bup was left out for want of its family record: the next look builds the list again


## Called every frame by the screen that shows the list.
func refresh() -> void:
	var stamp := [dishes.size(), DishView.watch_epoch]  # (any dish's list changing bumps the epoch, so the dishes are looked at only then)
	var version := _version
	if stamp != _stamp:
		_stamp = stamp
		_count = 0
		version = dishes.size()
		for d in dishes:
			_count += d.watched.size()
			version = version * 1000003 + d.get_instance_id() + d.watch_version * 7919  # (wraps: only a change of it matters)
	var count := _count
	empty_note.visible = count == 0  # (it says so when there is nothing in it)
	scroll.visible = count > 0
	if count == 0:
		_version = -1  # (so it is built afresh when it next has something)
		return
	var now := Time.get_ticks_msec()
	if version == _version and now - _looked_msec < LOOK_AGAIN_MSEC:
		return
	_looked_msec = now
	if version != _version or _waiting:
		_version = version
		_rebuild()
	else:
		for key: Array in _buttons:
			_style_entry(_buttons[key], key[0], key[1])


## A watched bup whose family record has not come yet (a thawed or loaded dish's, until the family tree has merged its lineage) is left
## out until it has, the list being built again at the next look.
func _rebuild() -> void:
	Nodes.clear_children(entries)
	_buttons.clear()
	_entries_list = []
	_waiting = false
	for d in dishes:
		for id in d.watched:
			_entries_list.append([d, id])
	_entries_list.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] if a[0] == b[0] else dishes.find(a[0]) < dishes.find(b[0]))  # (a dish's bups youngest first: the biggest number is the youngest)
	for pair: Array in _entries_list:
		var d: DishView = pair[0]
		var id: int = pair[1]
		var info := d.lineage_info(id)
		if info.is_empty():
			_waiting = true
			continue
		var entry := Button.new()
		_style_entry(entry, d, id)
		entry.pressed.connect(bup_chosen.emit.bind(d, id))
		var row := BupListRow.make(info, 12.0, entry, &"TightRow")
		var stop := Button.new()
		stop.icon = CLOSE_ICON
		stop.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stop.tooltip_text = Strings.t("watch.stop_tip")
		stop.theme_type_variation = &"IconButton"
		stop.focus_mode = Control.FOCUS_NONE
		stop.pressed.connect(d.unwatch_bup.bind(id))
		row.add_child(stop)
		entries.add_child(row)
		_buttons[[d, id]] = entry
	scroll.custom_minimum_size.y = clampf(entries.get_combined_minimum_size().y + 4.0, 24.0, SCROLL_MAX_HEIGHT)  # (as tall as its entries, up to this)


## A bup that has died keeps its place on the list, with its name in grey. With several dishes each entry says which dish its bup is in.
func _style_entry(entry: Button, d: DishView, id: int) -> void:
	var where := Strings.t("watch.in_dish", [numbers.get(d, 0)]) if dishes.size() > 1 else ""
	entry.text = d.bup_name(id) + where
	entry.theme_type_variation = &"CompactListButton" if d.has_bup(id) else &"DeceasedListButton"
