class_name DeathTrigger
extends Area3D

@export var damage_amount: int = 999999
@export var bypass_invulnerability: bool = true
@export var affect_enemies: bool = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not is_instance_valid(body):
		return

	if body.is_in_group("player"):
		if body.has_method("take_damage"):
			body.take_damage(damage_amount, bypass_invulnerability)
		return

	if affect_enemies and body.has_method("take_damage"):
		body.take_damage(damage_amount)
