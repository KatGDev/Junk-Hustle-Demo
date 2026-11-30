extends Area3D

signal checkpoint_activated(point: Area3D)

static var _active_checkpoint: Area3D = null

@export var spawn_marker_path: NodePath
@export var active_visual_path: NodePath

@onready var _spawn_marker: Node3D = get_node_or_null(spawn_marker_path)
@onready var _active_visual: Node3D = get_node_or_null(active_visual_path)


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_set_visual_active(_active_checkpoint == self)


func get_spawn_position() -> Vector3:
	if _spawn_marker:
		return _spawn_marker.global_position
	return global_position


func get_spawn_yaw() -> float:
	if _spawn_marker:
		return _spawn_marker.global_rotation.y
	return global_rotation.y


func activate() -> void:
	if _active_checkpoint == self:
		return

	var previous: Area3D = _active_checkpoint
	_active_checkpoint = self

	if is_instance_valid(previous) and previous.has_method("_set_visual_active"):
		previous._set_visual_active(false)

	_set_visual_active(true)
	checkpoint_activated.emit(self)


func _set_visual_active(is_active: bool) -> void:
	if _active_visual:
		_active_visual.visible = is_active


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		if body.has_method("set_respawn_point"):
			body.set_respawn_point(self)
		activate()
