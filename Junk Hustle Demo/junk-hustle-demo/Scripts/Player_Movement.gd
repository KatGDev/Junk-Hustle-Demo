extends CharacterBody3D

signal hp_changed(current_hp: int, max_hp: int)
signal died
signal respawned(spawn_position: Vector3)

@export_group("Movement")
@export var move_speed := 8.0
@export var acceleration := 20.0
@export var rotation_speed := 12.0
@export var jump_impulse := 12.0

@export_group("Camera")
@export_range(0.0, 1.0) var mouse_sensitivity := 0.005
@export var tilt_upper_limit := PI / 3.0
@export var tilt_lower_limit := -PI / 8.0

@export_group("Health")
@export var max_hp := 100
@export var invulnerability_duration := 1.0
@export var model_blink_interval := 0.08
@export var respawn_delay := 1.0
@export var respawn_invulnerability_duration := 1.0

@export_group("Damage Feedback")
@export var flash_color := Color(0.85, 0.08, 0.08, 0.35)
@export var notification_duration := 0.9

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

var _is_dead := false
var _invulnerability_timer := 0.0
var _blink_timer := 0.0
var _ui_tween: Tween

var _camera_input_direction := Vector2.ZERO
var _last_movement_direction := Vector3.BACK
var _gravity := -30.0
var _can_double_jump := false

@onready var _camera_pivot: Node3D = %"Camera Pivot"
@onready var _camera: Camera3D = %Camera3D
@onready var _model: Node3D = %RatMerch
@onready var _interaction_ray: RayCast3D = %RayCast3D

@onready var _health_bar: ProgressBar = $HUD/HealthBar
@onready var _damage_notification: Label = $HUD/DamageNotification
@onready var _damage_flash: ColorRect = $HUD/DamageFlash


func _ready() -> void:
	hp = max_hp
	if _health_bar:
		_health_bar.max_value = max_hp
		_health_bar.value = hp
	if _damage_notification:
		_damage_notification.modulate.a = 0.0
	if _damage_flash:
		_damage_flash.color = Color(flash_color.r, flash_color.g, flash_color.b, 0.0)
	hp_changed.emit(hp, max_hp)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		print("Mouse released (Visible)")
	elif event.is_action_pressed("left_click"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		print("Mouse captured")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		# DEBUG PRINT: Shows if events are firing and if the mouse is captured
		print("Mouse moved! Relative: ", event.relative, " | Mode: ", Input.get_mouse_mode())
		
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			_camera_input_direction += event.relative


func _physics_process(delta: float) -> void:
	_update_invulnerability(delta)

	# --- Camera Rotation ---
	_camera_pivot.rotation.y -= _camera_input_direction.x * mouse_sensitivity
	_camera_pivot.rotation.z -= _camera_input_direction.y * mouse_sensitivity
	_camera_pivot.rotation.z = clamp(_camera_pivot.rotation.z, tilt_lower_limit, tilt_upper_limit)

	_camera_input_direction = Vector2.ZERO

	if _is_dead:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
		velocity.y += _gravity * delta
		move_and_slide()
		return

	# --- Movement ---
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

	# --- Jump & Double Jump ---
	if is_on_floor():
		_can_double_jump = true

	if Input.is_action_just_pressed("jump"):
		if is_on_floor():
			velocity.y = jump_impulse
		elif _can_double_jump:
			velocity.y = jump_impulse
			_can_double_jump = false
	print("Input: ", raw_input, " | Vel: ", velocity)
	move_and_slide()

	# --- Model Rotation ---
	if move_direction.length() > 0.2:
		_last_movement_direction = move_direction
	var target_angle := Vector3.BACK.signed_angle_to(_last_movement_direction, Vector3.UP)
	_model.global_rotation.y = lerp_angle(_model.rotation.y, target_angle, rotation_speed * delta)

	# --- Interaction System ---
	if _interaction_ray.is_colliding():
		var hit_object: Object = _interaction_ray.get_collider()
		if hit_object and hit_object.has_method("interact"):
			if Input.is_action_just_pressed("interact"):
				hit_object.interact()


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
	if _is_dead or amount <= 0:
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
	if _is_dead or amount <= 0:
		return
	hp += amount


func revive(new_hp: int = -1) -> void:
	_is_dead = false
	_invulnerability_timer = 0.0
	_blink_timer = 0.0
	if _model:
		_model.visible = true
	hp = max_hp if new_hp < 0 else new_hp
	_update_health_ui(0)
	hp_changed.emit(hp, max_hp)


func _update_health_ui(delta_hp: int) -> void:
	if _ui_tween and _ui_tween.is_valid():
		_ui_tween.kill()
	_ui_tween = create_tween().set_parallel(true)

	if _health_bar:
		_health_bar.max_value = max_hp
		_ui_tween.tween_property(_health_bar, "value", float(hp), 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# Only show damage notification & flash when HP actually decreases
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
	_update_health_ui(0)
	hp_changed.emit(hp, max_hp)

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


var _active_respawn_point: Node3D = null


func set_respawn_point(point: Node3D) -> void:
	_active_respawn_point = point


func _find_respawn_point() -> Node3D:
	if is_instance_valid(_active_respawn_point) and _active_respawn_point.is_inside_tree():
		return _active_respawn_point

	var group_nodes := get_tree().get_nodes_in_group("respawn_point")
	for node in group_nodes:
		if node is Node3D and node.is_inside_tree():
			return node as Node3D

	var scene_root := get_tree().current_scene
	if scene_root:
		var found := scene_root.find_child("RespawnPoint", true, false)
		if found is Node3D:
			return found as Node3D

	push_warning("RespawnPoint not found in scene or 'respawn_point' group.")
	return null
