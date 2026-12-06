extends StaticBody3D

@export var dig_duration: float = 1.2
@export var cooldown_after_dig: float = 1.0
@export var message_duration: float = 3.0
@export var log_label_group: StringName = &"trash_log_label"

# Weighted rarity chances (higher weight = more common)
@export var rarity_weights: Dictionary = {
	"Common": 65.0,
	"Uncommon": 25.0,
	"Rare": 8.0,
	"Ultra Rare": 2.0,
}

# Cosmetic item pools per rarity
@export var item_pools: Dictionary = {
	"Common": [
		"Crumpled Receipt",
		"Half-Eaten Bagel",
		"Bent Soda Can",
		"Old Football",
		"Soggy Newspaper",
	],
	"Uncommon": [
		"Tarnished Spoon",
		"Full Soda Can",
		"Faded Bandana",
		"Cracked Sunglasses",
		"Oddly Clean Sock",
	],
	"Rare": [
		"Vintage Cassette Player",
		"Polished Brass Key",
		"Gas Canister",
		"Soup Can",
	],
	"Ultra Rare": [
		"Rubber Duck",
		"Crown of Tin Foil",
	],
}

var _is_digging: bool = false
var _cooldown_remaining: float = 0.0
var _message_token: int = 0

func _process(delta: float) -> void:
	if _cooldown_remaining > 0.0:
		_cooldown_remaining -= delta

func interact(interactor: Node = null) -> void:
	if _is_digging:
		_show_message("Already digging through the trash...", 1.5)
		return

	if _cooldown_remaining > 0.0:
		_show_message("Nothing else right now. Wait %.1fs." % _cooldown_remaining, 1.5)
		return

	_start_digging(interactor)

func _start_digging(interactor: Node = null) -> void:
	_is_digging = true
	_show_message("Digging through the trash...", dig_duration + 0.5)

	await get_tree().create_timer(dig_duration).timeout
	if not is_inside_tree():
		return

	var rolled_rarity := _roll_rarity()
	var item_name := _pick_item_for_rarity(rolled_rarity)

	var added := false
	if interactor and interactor.has_method("add_item"):
		added = interactor.add_item(item_name, rolled_rarity, 1)

	if added:
		_show_message("Found [%s]: %s (Added to bag)" % [rolled_rarity, item_name], message_duration)
	else:
		_show_message("Found [%s]: %s (Bag full!)" % [rolled_rarity, item_name], message_duration)

	print("[TrashCan] Found [%s]: %s | Added: %s" % [rolled_rarity, item_name, str(added)])

	_is_digging = false
	_cooldown_remaining = cooldown_after_dig

func _show_message(text: String, duration: float) -> void:
	var label := _get_log_label()
	if label == null:
		push_warning("TrashCan: No Label found in group '%s'." % String(log_label_group))
		return

	_message_token += 1
	var current_token := _message_token

	label.text = text
	label.visible = true

	await get_tree().create_timer(duration).timeout
	if current_token == _message_token and is_instance_valid(label):
		label.text = ""
		label.visible = false

func _get_log_label() -> Label:
	var nodes := get_tree().get_nodes_in_group(log_label_group)
	for node in nodes:
		if node is Label:
			return node
	return null

func _roll_rarity() -> String:
	var total_weight := 0.0
	for rarity in rarity_weights.keys():
		var w := float(rarity_weights[rarity])
		if w > 0.0 and item_pools.has(rarity) and not item_pools[rarity].is_empty():
			total_weight += w

	if total_weight <= 0.0:
		return "Common"

	var roll := randf_range(0.0, total_weight)
	var cumulative := 0.0

	for rarity in rarity_weights.keys():
		var w := float(rarity_weights[rarity])
		if w <= 0.0 or not item_pools.has(rarity) or item_pools[rarity].is_empty():
			continue
		cumulative += w
		if roll <= cumulative:
			return str(rarity)

	return "Common"

func _pick_item_for_rarity(rarity: String) -> String:
	var pool: Array = item_pools.get(rarity, [])
	if pool.is_empty():
		return "Mystery Lint"
	return str(pool[randi() % pool.size()])
