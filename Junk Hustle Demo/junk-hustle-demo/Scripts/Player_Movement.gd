extends CharacterBody3D

signal hp_changed(current_hp: int, max_hp: int)
signal died
signal respawned(spawn_position: Vector3)
signal inventory_changed(inventory: Array)
signal inventory_toggled(is_open: bool)
signal item_used(item_name: String, rarity: String)
signal money_changed(new_money: int)
signal debt_changed(remaining_debt: int)
signal victory_achieved

@export_group("Movement")
@export var move_speed := 8.0
@export var acceleration := 20.0
@export var rotation_speed := 12.0
@export var jump_impulse := 12.0

@export_group("Camera")
@export_range(0.0, 1.0) var mouse_sensitivity := 0.005
@export var tilt_upper_limit := PI / 3.0
@export var tilt_lower_limit := -PI / 8.0

@export_group("Interaction")
@export var raycast_yaw_offset_deg := -90.0

@export_group("UI")
@export var pause_action: StringName = &"pause button"

@export_group("Health")
@export var max_hp := 100
@export var invulnerability_duration := 1.0
@export var model_blink_interval := 0.08
@export var respawn_delay := 1.0
@export var respawn_invulnerability_duration := 1.0

@export_group("Damage Feedback")
@export var flash_color := Color(0.85, 0.08, 0.08, 0.35)
@export var notification_duration := 0.9

@export_group("Inventory")
@export var max_inventory_slots := 20
@export var inventory_action: StringName = &"Inventory"
@export var consumable_heal_amounts: Dictionary = {
	"Half-Eaten Bagel": 5,
	"Rubber Duck": 50,
	"Soup Can": 15,
	"Full Soda Can": 10,
}
@export var item_icons: Dictionary = {}

@export_group("Economy")
@export var starting_money: int = 0
@export var starting_debt: int = 250
@export var rarity_sell_prices: Dictionary = {
	"Common": 5,
	"Uncommon": 15,
	"Rare": 40,
	"Ultra Rare": 100,
}
@export var custom_sell_prices: Dictionary = {
	"Rubber Duck": 150,
	"Half-Eaten Bagel": 1,
}

var is_paused := false
var _pause_panel: PanelContainer

var hp: int = 100:
	set(value):
		var previous_hp := hp
		var clamped := clampi(value, 0, max_hp)
		if clamped == hp:
			return
		hp = clamped
		hp_changed.emit(hp, max_hp)
		_update_health_ui(hp - previous_hp)
		if hp <= 0 and not _is_dead:
			_die()

var money: int = 0:
	set(value):
		var clamped := maxi(0, value)
		if clamped == money:
			return
		money = clamped
		money_changed.emit(money)
		_refresh_money_ui()

var debt: int = 0:
	set(value):
		var clamped := maxi(0, value)
		if clamped == debt:
			return
		debt = clamped
		debt_changed.emit(debt)
		_refresh_debt_ui()
		if debt == 0 and not _has_won:
			_trigger_victory()

var inventory: Array[Dictionary] = []
var is_inventory_open := false
var is_shop_open := false

var _is_dead := false
var _has_won := false
var _invulnerability_timer := 0.0
var _blink_timer := 0.0
var _ui_tween: Tween
var _active_respawn_point: Node3D = null

var _camera_input_direction := Vector2.ZERO
var _last_movement_direction := Vector3.BACK
var _gravity := -30.0
var _can_double_jump := false

@onready var _hud: Node = get_node_or_null("HUD")
@onready var _camera_pivot: Node3D = %"Camera Pivot"
@onready var _camera: Camera3D = %Camera3D
@onready var _model: Node3D = %RatMerch
@onready var _interaction_ray: RayCast3D = %RayCast3D

@onready var _health_bar: ProgressBar = get_node_or_null("HUD/HealthBar")
@onready var _damage_notification: Label = get_node_or_null("HUD/DamageNotification")
@onready var _damage_flash: ColorRect = get_node_or_null("HUD/DamageFlash")
@onready var _inventory_button: Button = get_node_or_null("HUD/InventoryButton")
@onready var _money_label: Label = get_node_or_null("HUD/MoneyLabel")
@onready var _debt_label: Label = get_node_or_null("HUD/DebtLabel")

var _inventory_panel: Control
var _inventory_header_label: Label
var _inventory_rows_container: VBoxContainer
var _inventory_status_label: Label
var _victory_panel: PanelContainer


func _ready() -> void:
	if _health_bar:
		_health_bar.max_value = max_hp
		_health_bar.value = max_hp
	if _damage_notification:
		_damage_notification.modulate.a = 0.0
	if _damage_flash:
		_damage_flash.color = Color(flash_color.r, flash_color.g, flash_color.b, 0.0)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_pause_menu()

	_setup_interaction_ray()
	_setup_inventory_menu()
	_setup_money_ui()
	_setup_debt_ui()

	if _inventory_button:
		_inventory_button.pressed.connect(toggle_inventory)

	hp = max_hp
	money = starting_money
	debt = starting_debt

	_refresh_inventory_ui()
	_refresh_money_ui()
	_refresh_debt_ui()

	hp_changed.emit(hp, max_hp)
	inventory_changed.emit(inventory)
	inventory_toggled.emit(is_inventory_open)
	money_changed.emit(money)
	debt_changed.emit(debt)




func _input(event: InputEvent) -> void:
	if not pause_action.is_empty() and InputMap.has_action(pause_action) and event.is_action_pressed(pause_action):
		if not _is_dead and not _has_won:
			toggle_pause()
			get_viewport().set_input_as_handled()
		return

	if is_paused:
		return

	if event.is_action_pressed("ui_cancel"):
		if is_inventory_open:
			set_inventory_open(false)
		elif is_shop_open:
			set_shop_open(false)
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("left_click") and not is_inventory_open and not is_shop_open and not _has_won:
		if get_viewport().gui_get_hovered_control() == null:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not inventory_action.is_empty() and InputMap.has_action(inventory_action) and event.is_action_pressed(inventory_action):
		toggle_inventory()
		get_viewport().set_input_as_handled()
		return

	if is_paused:
		return

	if is_inventory_open or is_shop_open or _has_won:
		return

	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		_camera_input_direction += event.relative


func _physics_process(delta: float) -> void:
	_update_invulnerability(delta)

	if is_paused:
		return

	if _is_dead or is_inventory_open or is_shop_open or _has_won:
		_camera_input_direction = Vector2.ZERO
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
		velocity.y += _gravity * delta
		move_and_slide()
		return

	# Camera rotation
	_camera_pivot.rotation.y -= _camera_input_direction.x * mouse_sensitivity
	_camera_pivot.rotation.z -= _camera_input_direction.y * mouse_sensitivity
	_camera_pivot.rotation.z = clamp(_camera_pivot.rotation.z, tilt_lower_limit, tilt_upper_limit)
	_camera_input_direction = Vector2.ZERO

	# Horizontal movement
	var raw_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var forward := _camera.global_basis.z
	var right := _camera.global_basis.x
	var move_direction := forward * raw_input.y + right * raw_input.x
	move_direction.y = 0.0
	move_direction = move_direction.normalized()

	var y_velocity := velocity.y
	velocity.y = 0.0
	velocity = velocity.move_toward(move_direction * move_speed, acceleration * delta)
	velocity.y = y_velocity + _gravity * delta

	# Jump and double jump
	if is_on_floor():
		_can_double_jump = true

	if Input.is_action_just_pressed("jump"):
		if is_on_floor():
			velocity.y = jump_impulse
		elif _can_double_jump:
			velocity.y = jump_impulse
			_can_double_jump = false

	move_and_slide()

	# Model rotation and raycast sync
	if move_direction.length() > 0.2:
		_last_movement_direction = move_direction
	var target_angle := Vector3.BACK.signed_angle_to(_last_movement_direction, Vector3.UP)
	_model.global_rotation.y = lerp_angle(_model.global_rotation.y, target_angle, rotation_speed * delta)
	_sync_interaction_ray_rotation()

	# Interaction
	if _interaction_ray and Input.is_action_just_pressed("interact"):
		_interaction_ray.force_raycast_update()
		if _interaction_ray.is_colliding():
			var hit_object: Object = _interaction_ray.get_collider()
			if hit_object and hit_object.has_method("interact"):
				hit_object.interact(self)


# --- Menus & UI ---
func toggle_inventory() -> void:
	set_inventory_open(not is_inventory_open)

func toggle_pause() -> void:
	set_paused(not is_paused)


func set_paused(paused: bool) -> void:
	if (_is_dead or _has_won) and paused:
		return
	if is_paused == paused:
		return

	is_paused = paused
	_camera_input_direction = Vector2.ZERO
	get_tree().paused = is_paused

	if _pause_panel:
		_pause_panel.visible = is_paused

	if is_paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not is_inventory_open and not is_shop_open and not _has_won:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _setup_pause_menu() -> void:
	if not _hud:
		return

	var existing := _hud.get_node_or_null("PausePanel") as PanelContainer
	if existing:
		_pause_panel = existing
		_pause_panel.process_mode = Node.PROCESS_MODE_ALWAYS
		_pause_panel.visible = false
		return

	var panel := PanelContainer.new()
	panel.name = "PausePanel"
	panel.process_mode = Node.PROCESS_MODE_ALWAYS
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(320, 220)
	panel.position = Vector2(-160, -110)
	panel.visible = false

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Paused"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	vbox.add_child(title)

	var resume_btn := Button.new()
	resume_btn.name = "ResumeButton"
	resume_btn.text = "Resume"
	resume_btn.custom_minimum_size = Vector2(0, 40)
	resume_btn.pressed.connect(set_paused.bind(false))
	vbox.add_child(resume_btn)

	var quit_btn := Button.new()
	quit_btn.name = "QuitButton"
	quit_btn.text = "Quit"
	quit_btn.custom_minimum_size = Vector2(0, 40)
	quit_btn.pressed.connect(_on_quit_pressed)
	vbox.add_child(quit_btn)

	_hud.add_child(panel)
	_pause_panel = panel


func _on_quit_pressed() -> void:
	get_tree().paused = false
	get_tree().quit()

func set_inventory_open(open: bool) -> void:
	if (_is_dead or _has_won) and open:
		return
	if is_inventory_open == open:
		return
	if open and is_shop_open:
		set_shop_open(false)

	is_inventory_open = open
	_camera_input_direction = Vector2.ZERO

	if _inventory_panel:
		_inventory_panel.visible = is_inventory_open
	if _inventory_button:
		_inventory_button.text = "Close Inventory" if is_inventory_open else "Inventory"

	if is_inventory_open:
		if _inventory_status_label:
			_inventory_status_label.text = ""
		_refresh_inventory_ui()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not _has_won:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	inventory_toggled.emit(is_inventory_open)


func set_shop_open(open: bool) -> void:
	if (_is_dead or _has_won) and open:
		return
	if is_shop_open == open:
		return
	if open and is_inventory_open:
		set_inventory_open(false)

	is_shop_open = open
	_camera_input_direction = Vector2.ZERO

	if not _has_won:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_shop_open else Input.MOUSE_MODE_CAPTURED


func _setup_interaction_ray() -> void:
	if _interaction_ray:
		_interaction_ray.enabled = true


func _sync_interaction_ray_rotation() -> void:
	if _interaction_ray and _model:
		_interaction_ray.global_rotation.y = _model.global_rotation.y + deg_to_rad(raycast_yaw_offset_deg)


func _setup_money_ui() -> void:
	if _money_label or not _hud:
		return

	var label := Label.new()
	label.name = "MoneyLabel"
	label.text = "$0"
	label.position = Vector2(20, 60)
	label.add_theme_font_size_override("font_size", 22)
	_hud.add_child(label)
	_money_label = label


func _refresh_money_ui() -> void:
	if _money_label:
		_money_label.text = "$%d" % money


func _setup_debt_ui() -> void:
	if _debt_label or not _hud:
		return

	var label := Label.new()
	label.name = "DebtLabel"
	label.text = "Debt: $0"
	label.position = Vector2(20, 92)
	label.add_theme_font_size_override("font_size", 22)
	_hud.add_child(label)
	_debt_label = label


func _refresh_debt_ui() -> void:
	if _debt_label:
		_debt_label.text = "Debt: $%d" % debt


func _setup_inventory_menu() -> void:
	var existing_panel := get_node_or_null("HUD/InventoryPanel") as Control
	if existing_panel:
		_inventory_panel = existing_panel
		_inventory_header_label = existing_panel.get_node_or_null("Margin/VBox/HeaderBar/HeaderLabel") as Label
		_inventory_rows_container = existing_panel.get_node_or_null("Margin/VBox/Scroll/ItemRows") as VBoxContainer
		_inventory_status_label = existing_panel.get_node_or_null("Margin/VBox/StatusLabel") as Label
		var existing_close := existing_panel.get_node_or_null("Margin/VBox/HeaderBar/CloseButton") as Button
		if existing_close and not existing_close.pressed.is_connected(set_inventory_open.bind(false)):
			existing_close.pressed.connect(set_inventory_open.bind(false))
		_inventory_panel.visible = false
		return

	if not _hud:
		return

	var panel := PanelContainer.new()
	panel.name = "InventoryPanel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(440, 340)
	panel.position = Vector2(-220, -170)
	panel.visible = false

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.name = "VBox"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var header_bar := HBoxContainer.new()
	header_bar.name = "HeaderBar"
	vbox.add_child(header_bar)

	var header_label := Label.new()
	header_label.name = "HeaderLabel"
	header_label.text = "Inventory"
	header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_label.add_theme_font_size_override("font_size", 20)
	header_bar.add_child(header_label)

	var close_button := Button.new()
	close_button.name = "CloseButton"
	close_button.text = "X"
	close_button.custom_minimum_size = Vector2(32, 32)
	close_button.pressed.connect(set_inventory_open.bind(false))
	header_bar.add_child(close_button)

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

	var status_label := Label.new()
	status_label.name = "StatusLabel"
	status_label.text = ""
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(status_label)

	_hud.add_child(panel)

	_inventory_panel = panel
	_inventory_header_label = header_label
	_inventory_rows_container = rows
	_inventory_status_label = status_label


func _refresh_inventory_ui() -> void:
	if _inventory_header_label:
		if max_inventory_slots > 0:
			_inventory_header_label.text = "Inventory (%d/%d)" % [inventory.size(), max_inventory_slots]
		else:
			_inventory_header_label.text = "Inventory (%d)" % inventory.size()

	if not _inventory_rows_container:
		return

	for child in _inventory_rows_container.get_children():
		child.queue_free()

	if inventory.is_empty():
		var empty_label := Label.new()
		empty_label.text = "Your inventory is empty. Dig through trash cans to find items!"
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inventory_rows_container.add_child(empty_label)
		return

	for entry in inventory:
		var item_name := str(entry.get("name", "Unknown"))
		var rarity := str(entry.get("rarity", "Common"))
		var count := int(entry.get("count", 1))

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)

		var icon_tex := item_icons.get(item_name) as Texture2D
		if icon_tex:
			var icon_rect := TextureRect.new()
			icon_rect.texture = icon_tex
			icon_rect.custom_minimum_size = Vector2(36, 36)
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(icon_rect)

		var item_label := Label.new()
		item_label.text = "[%s] %s  x%d" % [rarity, item_name, count]
		item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(item_label)

		var use_btn := Button.new()
		use_btn.text = "Use"
		use_btn.pressed.connect(_on_use_item_button_pressed.bind(item_name))
		row.add_child(use_btn)

		var drop_btn := Button.new()
		drop_btn.text = "Drop"
		drop_btn.pressed.connect(_on_drop_item_button_pressed.bind(item_name))
		row.add_child(drop_btn)

		_inventory_rows_container.add_child(row)


func _show_victory_screen() -> void:
	if not _hud:
		return
	if is_instance_valid(_victory_panel):
		_victory_panel.visible = true
		return

	var panel := PanelContainer.new()
	panel.name = "VictoryPanel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(420, 200)
	panel.position = Vector2(-210, -100)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "YOU WIN! Debt Paid Off!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "All debts cleared through the vending machine."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(subtitle)

	_hud.add_child(panel)
	_victory_panel = panel


# --- Inventory & Economy Actions ---
func _on_use_item_button_pressed(item_name: String) -> void:
	use_item(item_name)


func _on_drop_item_button_pressed(item_name: String) -> void:
	if remove_item(item_name, 1) and _inventory_status_label:
		_inventory_status_label.text = "Dropped %s." % item_name


func use_item(item_name: String) -> bool:
	if not has_item(item_name, 1):
		return false

	var rarity := "Common"
	for entry in inventory:
		if entry.get("name", "") == item_name:
			rarity = str(entry.get("rarity", "Common"))
			break

	var healed := false
	if consumable_heal_amounts.has(item_name) and hp < max_hp:
		heal(int(consumable_heal_amounts[item_name]))
		healed = true

	remove_item(item_name, 1)
	item_used.emit(item_name, rarity)

	if _inventory_status_label:
		_inventory_status_label.text = "Used %s and restored HP!" % item_name if healed else "Used %s." % item_name

	return true


func add_item(item_name: String, rarity: String = "Common", amount: int = 1) -> bool:
	if item_name.is_empty() or amount <= 0:
		return false

	for entry in inventory:
		if entry.get("name", "") == item_name and entry.get("rarity", "Common") == rarity:
			entry["count"] = int(entry.get("count", 1)) + amount
			_refresh_inventory_ui()
			inventory_changed.emit(inventory)
			return true

	if max_inventory_slots > 0 and inventory.size() >= max_inventory_slots:
		push_warning("Inventory full (%d/%d). Could not add '%s'." % [inventory.size(), max_inventory_slots, item_name])
		return false

	inventory.append({
		"name": item_name,
		"rarity": rarity,
		"count": amount,
	})
	_refresh_inventory_ui()
	inventory_changed.emit(inventory)
	return true


func remove_item(item_name: String, amount: int = 1) -> bool:
	if item_name.is_empty() or amount <= 0:
		return false

	for i in range(inventory.size()):
		var entry := inventory[i]
		if entry.get("name", "") == item_name:
			var current_count := int(entry.get("count", 1))
			if current_count < amount:
				return false
			if current_count == amount:
				inventory.remove_at(i)
			else:
				entry["count"] = current_count - amount
			_refresh_inventory_ui()
			inventory_changed.emit(inventory)
			return true

	return false


func has_item(item_name: String, amount: int = 1) -> bool:
	if item_name.is_empty() or amount <= 0:
		return false

	for entry in inventory:
		if entry.get("name", "") == item_name:
			return int(entry.get("count", 1)) >= amount
	return false


func clear_inventory() -> void:
	inventory.clear()
	_refresh_inventory_ui()
	inventory_changed.emit(inventory)


func get_inventory_summary() -> Array[String]:
	var lines: Array[String] = []
	for entry in inventory:
		lines.append("[%s] %s x%d" % [
			str(entry.get("rarity", "Common")),
			str(entry.get("name", "Unknown")),
			int(entry.get("count", 1)),
		])
	return lines


func get_item_sell_price(item_name: String, rarity: String = "Common") -> int:
	if custom_sell_prices.has(item_name):
		return maxi(0, int(custom_sell_prices[item_name]))
	if rarity_sell_prices.has(rarity):
		return maxi(0, int(rarity_sell_prices[rarity]))
	return 1


func sell_item(item_name: String, rarity: String = "Common", amount: int = 1) -> int:
	if amount <= 0:
		return 0

	var unit_price := get_item_sell_price(item_name, rarity)
	var total_earned := unit_price * amount

	if not _remove_item_exact(item_name, rarity, amount) and not remove_item(item_name, amount):
		return 0

	money += total_earned
	return total_earned


func pay_debt(amount: int = -1) -> int:
	if _has_won or debt <= 0 or money <= 0:
		return 0

	var target_pay := debt if amount < 0 else mini(amount, debt)
	var actual_paid := mini(money, target_pay)
	if actual_paid <= 0:
		return 0

	money -= actual_paid
	debt -= actual_paid
	return actual_paid


func _remove_item_exact(item_name: String, rarity: String, amount: int) -> bool:
	for i in range(inventory.size()):
		var entry := inventory[i]
		if entry.get("name", "") == item_name and entry.get("rarity", "Common") == rarity:
			var current_count := int(entry.get("count", 1))
			if current_count < amount:
				return false
			if current_count == amount:
				inventory.remove_at(i)
			else:
				entry["count"] = current_count - amount
			_refresh_inventory_ui()
			inventory_changed.emit(inventory)
			return true
	return false


# --- Health, Death & Respawn ---
func _update_invulnerability(delta: float) -> void:
	if _invulnerability_timer <= 0.0:
		return

	_invulnerability_timer = maxf(0.0, _invulnerability_timer - delta)
	_blink_timer -= delta

	if _blink_timer <= 0.0:
		_blink_timer = model_blink_interval
		if _model:
			_model.visible = not _model.visible

	if _invulnerability_timer <= 0.0:
		_blink_timer = 0.0
		if _model:
			_model.visible = true


func take_damage(amount: int, ignore_invulnerability := false) -> void:
	if _is_dead or _has_won or amount <= 0:
		return
	if not ignore_invulnerability and _invulnerability_timer > 0.0:
		return

	hp -= amount
	if invulnerability_duration > 0.0 and not _is_dead:
		_invulnerability_timer = invulnerability_duration
		_blink_timer = model_blink_interval
		if _model:
			_model.visible = false


func heal(amount: int) -> void:
	if _is_dead or _has_won or amount <= 0:
		return
	hp += amount


func revive(new_hp: int = -1) -> void:
	_is_dead = false
	_invulnerability_timer = 0.0
	_blink_timer = 0.0
	if _model:
		_model.visible = true
	hp = max_hp if new_hp < 0 else new_hp
	if _health_bar:
		_update_health_ui(0)


func _update_health_ui(delta_hp: int) -> void:
	if _ui_tween and _ui_tween.is_valid():
		_ui_tween.kill()
	_ui_tween = create_tween().set_parallel(true)

	if _health_bar:
		_health_bar.max_value = max_hp
		_ui_tween.tween_property(_health_bar, "value", float(hp), 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if delta_hp < 0:
		var lost: int = absi(delta_hp)
		if _damage_notification:
			_damage_notification.text = "DEFEATED!" if hp <= 0 else "-%d HP" % lost
			_damage_notification.modulate.a = 1.0
			_ui_tween.tween_property(_damage_notification, "modulate:a", 0.0, notification_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

		if _damage_flash:
			_damage_flash.color = flash_color
			var faded := Color(flash_color.r, flash_color.g, flash_color.b, 0.0)
			_ui_tween.tween_property(_damage_flash, "color", faded, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _die() -> void:
	if _is_dead:
		return
	set_inventory_open(false)
	set_shop_open(false)
	_is_dead = true
	_invulnerability_timer = 0.0
	_blink_timer = 0.0
	if _model:
		_model.visible = true
	died.emit()

	if respawn_delay > 0.0:
		await get_tree().create_timer(respawn_delay).timeout
	if not is_inside_tree() or not _is_dead:
		return
	_respawn()


func _respawn() -> void:
	var spawn_node := _find_respawn_point()
	if spawn_node:
		if spawn_node.has_method("get_spawn_position"):
			global_position = spawn_node.get_spawn_position()
		else:
			global_position = spawn_node.global_position

		if spawn_node.has_method("get_spawn_yaw"):
			rotation.y = spawn_node.get_spawn_yaw()
		else:
			rotation.y = spawn_node.rotation.y

	velocity = Vector3.ZERO
	_can_double_jump = true
	_is_dead = false
	hp = max_hp
	if _health_bar:
		_update_health_ui(0)

	if respawn_invulnerability_duration > 0.0:
		_invulnerability_timer = respawn_invulnerability_duration
		_blink_timer = model_blink_interval
		if _model:
			_model.visible = false
	else:
		_invulnerability_timer = 0.0
		_blink_timer = 0.0
		if _model:
			_model.visible = true

	respawned.emit(global_position)


func _trigger_victory() -> void:
	if _has_won:
		return
	_has_won = true
	set_inventory_open(false)
	set_shop_open(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	victory_achieved.emit()
	_show_victory_screen()


func set_respawn_point(point: Node3D) -> void:
	_active_respawn_point = point


func _find_respawn_point() -> Node3D:
	if is_instance_valid(_active_respawn_point) and _active_respawn_point.is_inside_tree():
		return _active_respawn_point

	for node in get_tree().get_nodes_in_group("respawn_point"):
		if node is Node3D and node.is_inside_tree():
			return node as Node3D

	var scene_root := get_tree().current_scene
	if scene_root:
		var found := scene_root.find_child("RespawnPoint", true, false)
		if found is Node3D:
			return found as Node3D

	push_warning("RespawnPoint not found in scene or 'respawn_point' group.")
	return null
