extends Node3D

@export var target_offset: Vector3 = Vector3(6.0, 0.0, 0.0)
@export var speed: float = 3.0
@export var pause_duration: float = 0.6

@onready var platform: AnimatableBody3D = $PlatformBody

var _start_pos: Vector3
var _end_pos: Vector3
var _goal_pos: Vector3
var _pause_timer: float = 0.0

func _ready() -> void:
	_start_pos = platform.position
	_end_pos = _start_pos + target_offset
	_goal_pos = _end_pos

func _physics_process(delta: float) -> void:
	if _pause_timer > 0.0:
		_pause_timer -= delta
		return

	platform.position = platform.position.move_toward(_goal_pos, speed * delta)

	if platform.position.is_equal_approx(_goal_pos):
		_goal_pos = _start_pos if _goal_pos.is_equal_approx(_end_pos) else _end_pos
		_pause_timer = pause_duration
