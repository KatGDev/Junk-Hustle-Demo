extends StaticBody3D

signal item_sold(item_name: String, rarity: String, amount: int, earned: int)
signal debt_paid(paid_amount: int, remaining_debt: int)

@export var machine_title: String = "Vending Machine"
@export var price_multiplier: float = 1.0
@export var log_label_group: StringName = &"trash_log_label"

var _buyer: Node = null
var _panel: PanelContainer
var _header_label: Label
var _rows_container: VBoxContainer
var _status_label: Label


func _on_pay_debt_pressed() -> void:
	if not _buyer or not _buyer.has_method("pay_debt"):
		return

	var paid := int(_buyer.pay_debt(-1))
	if paid <= 0:
		if _status_label:
			_status_label.text = "Not enough money to pay toward debt."
		return

	var remaining := int(_buyer.debt) if "debt" in _buyer else 0
	debt_paid.emit(paid, remaining)

	if remaining <= 0:
		_close_shop()
		_show_status("Debt completely paid off — You win!", 4.0)
	else:
		if _status_label:
			_status_label.text = "Paid $%d toward debt! ($%d remaining)" % [paid, remaining]
		_show_status("Paid $%d toward debt ($%d left)" % [paid, remaining], 2.5)
		_refresh_shop_rows()


func interact(interactor: Node = null) -> void:
	if interactor == null or not interactor.has_method("sell_item"):
		_show_status("Nothing happens.")
		return

	_buyer = interactor
	_ensure_shop_ui()

	var is_open := _panel != null and _panel.visible
	if is_open:
		_close_shop()
	else:
		_open_shop()


func _open_shop() -> void:
	if _buyer.has_method("set_shop_open"):
		_buyer.set_shop_open(true)

	if _buyer.has_signal("inventory_changed"):
		if not _buyer.inventory_changed.is_connected(_refresh_shop_rows):
			_buyer.inventory_changed.connect(_refresh_shop_rows)

	if _status_label:
		_status_label.text = ""

	_refresh_shop_rows()
	if _panel:
		_panel.visible = true


func _close_shop() -> void:
	if _panel:
		_panel.visible = false

	if _buyer and _buyer.has_signal("inventory_changed"):
		if _buyer.inventory_changed.is_connected(_refresh_shop_rows):
			_buyer.inventory_changed.disconnect(_refresh_shop_rows)

	if _buyer and _buyer.has_method("set_shop_open"):
		_buyer.set_shop_open(false)


func _get_unit_price(item_name: String, rarity: String) -> int:
	var base_price := 1
	if _buyer and _buyer.has_method("get_item_sell_price"):
		base_price = int(_buyer.get_item_sell_price(item_name, rarity))
	return maxi(1, int(round(float(base_price) * price_multiplier)))


func _sell_entry(item_name: String, rarity: String, amount: int) -> void:
	if not _buyer or not _buyer.has_method("sell_item"):
		return

	var unit_price := _get_unit_price(item_name, rarity)
	var count_to_sell := mini(amount, 1)
	if count_to_sell <= 0:
		return

	# Remove via player's sell_item and apply machine price_multiplier cleanly
	var base_unit := int(_buyer.get_item_sell_price(item_name, rarity)) if _buyer.has_method("get_item_sell_price") else unit_price
	var base_earned := int(_buyer.sell_item(item_name, rarity, count_to_sell))
	if base_earned <= 0:
		if _status_label:
			_status_label.text = "Could not sell %s." % item_name
		return

	var adjusted_total := maxi(1, int(round(float(base_earned) * price_multiplier)))
	var extra_bonus := adjusted_total - base_earned
	if extra_bonus != 0 and "money" in _buyer:
		_buyer.money = maxi(0, int(_buyer.money) + extra_bonus)

	item_sold.emit(item_name, rarity, count_to_sell, adjusted_total)
	if _status_label:
		_status_label.text = "Sold %s for $%d!" % [item_name, adjusted_total]
	_show_status("Sold [%s] %s (+$%d)" % [rarity, item_name, adjusted_total], 2.0)
	_refresh_shop_rows()


func _refresh_shop_rows(_new_inventory: Variant = null) -> void:
	if not _rows_container:
		return

	for child in _rows_container.get_children():
		child.queue_free()

	var buyer_money := int(_buyer.money) if (_buyer and "money" in _buyer) else 0
	var buyer_debt := int(_buyer.debt) if (_buyer and "debt" in _buyer) else 0

	if _header_label:
		_header_label.text = "%s  |  Balance: $%d  |  Debt: $%d" % [machine_title, buyer_money, buyer_debt]

	if buyer_debt > 0 and _buyer and _buyer.has_method("pay_debt"):
		var debt_row := HBoxContainer.new()
		debt_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		debt_row.add_theme_constant_override("separation", 8)

		var payable_now := mini(buyer_money, buyer_debt)
		var debt_lbl := Label.new()
		debt_lbl.text = "Remaining Debt: $%d" % buyer_debt
		debt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		debt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		debt_row.add_child(debt_lbl)

		var pay_btn := Button.new()
		pay_btn.text = "Pay Off Debt ($%d)" % payable_now if payable_now > 0 else "Pay Off Debt (Need $)"
		pay_btn.disabled = payable_now <= 0
		pay_btn.pressed.connect(_on_pay_debt_pressed)
		debt_row.add_child(pay_btn)

		_rows_container.add_child(debt_row)
		_rows_container.add_child(HSeparator.new())

	var inv_list: Array = []
	if _buyer and "inventory" in _buyer and _buyer.inventory is Array:
		inv_list = _buyer.inventory

	if inv_list.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No items in inventory to sell."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rows_container.add_child(empty_lbl)
		return

	for entry in inv_list:
		if not (entry is Dictionary):
			continue
		var item_name := str(entry.get("name", "Unknown"))
		var rarity := str(entry.get("rarity", "Common"))
		var count := int(entry.get("count", 1))
		var price := _get_unit_price(item_name, rarity)

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)

		var lbl := Label.new()
		lbl.text = "[%s] %s  x%d  ($%d each)" % [rarity, item_name, count, price]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(lbl)

		var sell_one_btn := Button.new()
		sell_one_btn.text = "Sell ($%d)" % price
		sell_one_btn.pressed.connect(_sell_entry.bind(item_name, rarity, 1))
		row.add_child(sell_one_btn)

		_rows_container.add_child(row)


func _ensure_shop_ui() -> void:
	if is_instance_valid(_panel):
		return

	var hud: Node = null
	if _buyer:
		hud = _buyer.get_node_or_null("HUD")
	if hud == null and get_tree().current_scene:
		hud = get_tree().current_scene.find_child("HUD", true, false)
	if hud == null:
		push_warning("VendingMachine: Could not find HUD node.")
		return

	var existing := hud.get_node_or_null("VendingShopPanel") as PanelContainer
	if existing:
		_panel = existing
		_header_label = existing.get_node_or_null("Margin/VBox/HeaderBar/HeaderLabel") as Label
		_rows_container = existing.get_node_or_null("Margin/VBox/Scroll/SellRows") as VBoxContainer
		_status_label = existing.get_node_or_null("Margin/VBox/StatusLabel") as Label
		_panel.visible = false
		return

	var panel := PanelContainer.new()
	panel.name = "VendingShopPanel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(460, 340)
	panel.position = Vector2(-230, -170)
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
	header_label.text = machine_title
	header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_label.add_theme_font_size_override("font_size", 20)
	header_bar.add_child(header_label)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "X"
	close_btn.custom_minimum_size = Vector2(32, 32)
	close_btn.pressed.connect(_close_shop)
	header_bar.add_child(close_btn)

	vbox.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var rows := VBoxContainer.new()
	rows.name = "SellRows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)

	var status_label := Label.new()
	status_label.name = "StatusLabel"
	status_label.text = ""
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(status_label)

	hud.add_child(panel)

	_panel = panel
	_header_label = header_label
	_rows_container = rows
	_status_label = status_label


func _show_status(msg: String, duration: float = 2.0) -> void:
	for node in get_tree().get_nodes_in_group(log_label_group):
		if node is Label:
			node.text = msg
			node.visible = true
			await get_tree().create_timer(duration).timeout
			if is_instance_valid(node) and node.text == msg:
				node.text = ""
			return
