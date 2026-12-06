extends Panel

signal use_requested(item_name: String)
signal drop_requested(item_name: String)
signal visibility_changed_by_user(is_open: bool)

@export var toggle_button_path: NodePath = NodePath("../InventoryButton")

var is_open: bool = false:
	set(value):
		is_open = value
		visible = is_open
		if _toggle_button:
			_toggle_button.text = "Close Inventory" if is_open else "Inventory"

var _toggle_button: Button
var _header_label: Label
var _rows_container: VBoxContainer
var _status_label: Label


func _ready() -> void:
	custom_minimum_size = Vector2(440, 340)
	_build_ui_if_missing()

	if not toggle_button_path.is_empty():
		_toggle_button = get_node_or_null(toggle_button_path) as Button
		if _toggle_button and not _toggle_button.pressed.is_connected(toggle):
			_toggle_button.pressed.connect(toggle)

	is_open = false


func _build_ui_if_missing() -> void:
	_header_label = get_node_or_null("Margin/VBox/HeaderBar/HeaderLabel") as Label
	_rows_container = get_node_or_null("Margin/VBox/Scroll/ItemRows") as VBoxContainer
	_status_label = get_node_or_null("Margin/VBox/StatusLabel") as Label

	if _header_label and _rows_container and _status_label:
		var existing_close := get_node_or_null("Margin/VBox/HeaderBar/CloseButton") as Button
		if existing_close and not existing_close.pressed.is_connected(set_open.bind(false)):
			existing_close.pressed.connect(set_open.bind(false))
		return

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.name = "VBox"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var header_bar := HBoxContainer.new()
	header_bar.name = "HeaderBar"
	vbox.add_child(header_bar)

	var header := Label.new()
	header.name = "HeaderLabel"
	header.text = "Inventory"
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_theme_font_size_override("font_size", 20)
	header_bar.add_child(header)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "X"
	close_btn.custom_minimum_size = Vector2(32, 32)
	close_btn.pressed.connect(_on_close_pressed)
	header_bar.add_child(close_btn)

	vbox.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var rows := VBoxContainer.new()
	rows.name = "ItemRows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)

	var status := Label.new()
	status.name = "StatusLabel"
	status.text = ""
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(status)

	_header_label = header
	_rows_container = rows
	_status_label = status


func _on_close_pressed() -> void:
	set_open(false)
	visibility_changed_by_user.emit(false)


func toggle() -> void:
	set_open(not is_open)
	visibility_changed_by_user.emit(is_open)


func set_open(open: bool) -> void:
	is_open = open
	if is_open and _status_label:
		_status_label.text = ""


func set_status(message: String) -> void:
	if _status_label:
		_status_label.text = message


func refresh_items(items: Array[Dictionary], max_slots: int) -> void:
	if _header_label:
		if max_slots > 0:
			_header_label.text = "Inventory (%d/%d)" % [items.size(), max_slots]
		else:
			_header_label.text = "Inventory (%d)" % items.size()

	if not _rows_container:
		return

	for child in _rows_container.get_children():
		child.queue_free()

	if items.is_empty():
		var empty_label := Label.new()
		empty_label.text = "Your inventory is empty. Dig through trash cans to find items!"
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rows_container.add_child(empty_label)
		return

	for entry in items:
		var item_name := str(entry.get("name", "Unknown"))
		var rarity := str(entry.get("rarity", "Common"))
		var count := int(entry.get("count", 1))

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)

		var label := Label.new()
		label.text = "[%s] %s  x%d" % [rarity, item_name, count]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)

		var use_btn := Button.new()
		use_btn.text = "Use"
		use_btn.pressed.connect(use_requested.emit.bind(item_name))
		row.add_child(use_btn)

		var drop_btn := Button.new()
		drop_btn.text = "Drop"
		drop_btn.pressed.connect(drop_requested.emit.bind(item_name))
		row.add_child(drop_btn)

		_rows_container.add_child(row)
