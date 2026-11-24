extends CharacterBody3D

enum State { WANDER, CHASE }

@export var move_speed: float = 4.0
@export var chase_speed: float = 5.0
@export var wander_radius: float = 5.0
@export var detection_radius: float = 8.0
@export var wait_time_min: float = 1.0
@export var wait_time_max: float = 3.0
@export var turn_speed: float = 8.0

@export_group("Jumping")
@export var jump_impulse: float = 11.0
@export var gravity: float = -30.0
@export var jump_height_threshold: float = 1.2
@export var jump_cooldown: float = 0.4
@export var allow_double_jump: bool = false

@onready var detection_area: Area3D = $DetectionRadius
@onready var detection_shape: CollisionShape3D = $DetectionRadius/DetectionArea

var state: State = State.WANDER
var player: Node3D = null
var wander_target: Vector3
var is_waiting: bool = false
var wait_timer: float = 0.0
var jump_cooldown_timer: float = 0.0
var _can_double_jump: bool = false

func _ready() -> void:
	# Sync the Area3D sphere radius with the exported detection_radius
	if detection_shape.shape is SphereShape3D:
		detection_shape.shape.radius = detection_radius

	detection_area.body_entered.connect(_on_detection_area_body_entered)
	detection_area.body_exited.connect(_on_detection_area_body_exited)

	_pick_new_wander_target()

func _physics_process(delta: float) -> void:
	if is_on_floor():
		_can_double_jump = true

	# Apply gravity using the player's negative gravity convention
	velocity.y += gravity * delta

	if jump_cooldown_timer > 0.0:
		jump_cooldown_timer -= delta

	match state:
		State.WANDER:
			_process_wander(delta)
		State.CHASE:
			_process_chase(delta)

	move_and_slide()

func _process_wander(delta: float) -> void:
	if is_waiting:
		velocity.x = move_toward(velocity.x, 0.0, move_speed * delta * 4.0)
		velocity.z = move_toward(velocity.z, 0.0, move_speed * delta * 4.0)
		wait_timer -= delta
		if wait_timer <= 0.0:
			is_waiting = false
			_pick_new_wander_target()
		return

	var to_target := wander_target - global_position
	to_target.y = 0.0

	# Arrived at wander destination
	if to_target.length() < 0.5:
		is_waiting = true
		wait_timer = randf_range(wait_time_min, wait_time_max)
		return

	var direction := to_target.normalized()
	_move_toward_direction(direction, move_speed, delta)

func _process_chase(delta: float) -> void:
	if not is_instance_valid(player):
		_return_to_wander()
		return

	var vertical_diff := player.global_position.y - global_position.y
	if jump_cooldown_timer <= 0.0 and vertical_diff > jump_height_threshold:
		if is_on_floor():
			_perform_jump()
		elif allow_double_jump and _can_double_jump and velocity.y < 0.0:
			_perform_jump()
			_can_double_jump = false

	var to_player := player.global_position - global_position
	to_player.y = 0.0

	if to_player.length() > 0.1:
		var direction := to_player.normalized()
		_move_toward_direction(direction, chase_speed, delta)

func _perform_jump() -> void:
	velocity.y = jump_impulse
	jump_cooldown_timer = jump_cooldown

func _move_toward_direction(direction: Vector3, speed: float, delta: float) -> void:
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

	# Smoothly rotate enemy toward movement direction
	var target_angle := atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, target_angle, turn_speed * delta)

func _pick_new_wander_target() -> void:
	var random_angle := randf_range(0.0, TAU)
	var random_dist := randf_range(2.0, wander_radius)
	var offset := Vector3(cos(random_angle), 0.0, sin(random_angle)) * random_dist
	wander_target = global_position + offset

func _return_to_wander() -> void:
	state = State.WANDER
	player = null
	is_waiting = false
	_pick_new_wander_target()

func _on_detection_area_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		player = body
		state = State.CHASE
		is_waiting = false

func _on_detection_area_body_exited(body: Node3D) -> void:
	if body == player:
		_return_to_wander()
