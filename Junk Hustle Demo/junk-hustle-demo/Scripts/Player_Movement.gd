extends CharacterBody3D

@export_group("Movement")
@export var move_speed := 8.0
@export var acceleration := 20.0
@export var rotation_speed := 12.0
@export var jump_impulse := 12.0

@export_group("Camera")
@export_range(0.0, 1.0) var mouse_sensitivity := 0.005
@export var tilt_upper_limit := PI / 3.0
@export var tilt_lower_limit := -PI / 8.0

var _camera_input_direction := Vector2.ZERO
var _last_movement_direction := Vector3.BACK
var _gravity := -30.0
var _can_double_jump := false

@onready var _camera_pivot: Node3D = %"Camera Pivot"
@onready var _camera: Camera3D = %Camera3D
@onready var _model: Node3D = %MeshInstance3D
@onready var _interaction_ray: RayCast3D = %RayCast3D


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
	# --- Camera Rotation ---
	_camera_pivot.rotation.y -= _camera_input_direction.x * mouse_sensitivity
	_camera_pivot.rotation.z -= _camera_input_direction.y * mouse_sensitivity
	_camera_pivot.rotation.z = clamp(_camera_pivot.rotation.z, tilt_lower_limit, tilt_upper_limit)

	_camera_input_direction = Vector2.ZERO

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

	move_and_slide()

	# --- Model Rotation ---
	if move_direction.length() > 0.2:
		_last_movement_direction = move_direction
	var target_angle := Vector3.BACK.signed_angle_to(_last_movement_direction, Vector3.UP)
	_model.global_rotation.y = lerp_angle(_model.rotation.y, target_angle, rotation_speed * delta)

	# --- Interaction System ---
	if _interaction_ray.is_colliding():
		var hit_object = _interaction_ray.get_collider()
		if hit_object and hit_object.has_method("interact"):
			if Input.is_action_just_pressed("interact"):
				hit_object.interact()
