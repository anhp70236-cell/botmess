extends CanvasLayer
## Màn hình Tạm Dừng (Pause Menu) kết hợp Túi Đồ & Trang Bị (Inventory/Equipment) tiếng Việt tương tác thực tế.

var _root_ctrl: Control
var _stats_label: RichTextLabel
var _items_vbox: VBoxContainer
var _feedback_label: Label
var _settings_modal: Control
var _player_ref: PlayerController
var _hud_ref: HUDController

func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()

func bind_world(_world: Node3D, player: PlayerController, hud: HUDController) -> void:
	_player_ref = player
	_hud_ref = hud

func open_pause(_focus_inventory: bool = false) -> void:
	visible = true
	get_tree().paused = true
	Engine.time_scale = 1.0
	_refresh_stats_and_inventory()

func close_pause() -> void:
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_ui", "ui_click")
	visible = false
	get_tree().paused = false

func _build_ui() -> void:
	_root_ctrl = Control.new()
	_root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root_ctrl)

	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.02, 0.06, 0.78)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_ctrl.add_child(bg)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(1040, 560)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.offset_left = -520
	card.offset_top = -280
	card.offset_right = 520
	card.offset_bottom = 280
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.16, 0.96)
	sb.border_color = Color(0.92, 0.75, 0.34, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	card.add_theme_stylebox_override("panel", sb)
	_root_ctrl.add_child(card)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 26)
	card.add_child(hbox)

	# Cột trái: Thông số Nhân vật & Các nút điều hướng Pause
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(410, 0)
	left_col.add_theme_constant_override("separation", 12)
	hbox.add_child(left_col)

	var title_l := Label.new()
	title_l.text = "⏸ TẠM DỪNG & CHỈ SỐ HIỆP SĨ"
	title_l.add_theme_font_size_override("font_size", 23)
	title_l.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	left_col.add_child(title_l)

	_stats_label = RichTextLabel.new()
	_stats_label.bbcode_enabled = true
	_stats_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_child(_stats_label)

	var btn_resume := Button.new()
	btn_resume.text = "▶ TIẾP TỤC CHIẾN ĐẤU"
	btn_resume.custom_minimum_size = Vector2(0, 48)
	btn_resume.pressed.connect(close_pause)
	left_col.add_child(btn_resume)

	var btn_save := Button.new()
	btn_save.text = "💾 LƯU TIẾN TRÌNH NGAY"
	btn_save.custom_minimum_size = Vector2(0, 46)
	btn_save.pressed.connect(func() -> void:
		if has_node("/root/SaveManager") and _player_ref:
			get_node("/root/SaveManager").call("capture_from_player_and_save", _player_ref)
			_feedback_label.text = "✔ Đã lưu tiến trình an toàn!"
	)
	left_col.add_child(btn_save)

	var btn_settings := Button.new()
	btn_settings.text = "⚙ CÀI ĐẶT ÂM THANH & ĐỒ HỌA"
	btn_settings.custom_minimum_size = Vector2(0, 46)
	btn_settings.pressed.connect(_open_settings)
	left_col.add_child(btn_settings)

	var btn_menu := Button.new()
	btn_menu.text = "🏠 VỀ MENU CHÍNH"
	btn_menu.custom_minimum_size = Vector2(0, 46)
	btn_menu.pressed.connect(func() -> void:
		if has_node("/root/SaveManager") and _player_ref:
			get_node("/root/SaveManager").call("capture_from_player_and_save", _player_ref)
		visible = false
		GameManager.return_to_main_menu()
	)
	left_col.add_child(btn_menu)

	# Cột phải: Túi đồ & Trang bị tương tác
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 10)
	hbox.add_child(right_col)

	var title_r := Label.new()
	title_r.text = "🎒 TÚI ĐỒ & TRANG BỊ"
	title_r.add_theme_font_size_override("font_size", 23)
	title_r.add_theme_color_override("font_color", Color(0.58, 0.88, 1.0))
	right_col.add_child(title_r)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_child(scroll)

	_items_vbox = VBoxContainer.new()
	_items_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(_items_vbox)

	_feedback_label = Label.new()
	_feedback_label.text = "Chạm 'Dùng' hoặc 'Trang bị' để sử dụng vật phẩm."
	_feedback_label.add_theme_color_override("font_color", Color(0.95, 0.90, 0.55))
	right_col.add_child(_feedback_label)

func _refresh_stats_and_inventory() -> void:
	if not has_node("/root/SaveManager"):
		return
	var sm := get_node("/root/SaveManager")
	var st: Dictionary = sm.get("state")
	var equip: Dictionary = st.get("equipment", {})
	var w_name: String = ItemDatabase.get_item(String(equip.get("weapon", ""))).get("name", "Chưa trang bị")
	var a_name: String = ItemDatabase.get_item(String(equip.get("armor", ""))).get("name", "Chưa trang bị")
	var r_name: String = ItemDatabase.get_item(String(equip.get("accessory", ""))).get("name", "Chưa trang bị")

	if _player_ref:
		_stats_label.text = (
			"[b]Cấp độ:[/b] %d  (EXP: %d / %d)\n" % [_player_ref.level, _player_ref.current_exp, _player_ref.exp_to_next] +
			"[b]Sinh Lực (HP):[/b] %d / %d\n" % [int(_player_ref.current_hp), int(_player_ref.max_hp)] +
			"[b]Năng Lượng:[/b] %d / %d\n" % [int(_player_ref.current_energy), int(_player_ref.max_energy)] +
			"[b]Tấn Công:[/b] %d   •   [b]Phòng Thủ:[/b] %d\n" % [int(_player_ref.get_total_attack()), int(_player_ref.get_total_defense())] +
			"[b]Tỷ lệ Chí mạng:[/b] %d%%   •   [b]Vàng:[/b] %d\n\n" % [int(roundf(_player_ref.get_total_crit_chance() * 100.0)), int(st.get("gold", 0))] +
			"[color=#ffd86b][b]Vũ khí:[/b][/color] %s\n[color=#8cd4ff][b]Giáp trụ:[/b][/color] %s\n[color=#e29eff][b]Phụ kiện:[/b][/color] %s" % [w_name, a_name, r_name]
		)

	for child in _items_vbox.get_children():
		child.queue_free()

	var inv: Dictionary = st.get("inventory", {})
	for item_id in inv.keys():
		var qty := int(inv[item_id])
		if qty <= 0 or not ItemDatabase.has_item_def(item_id):
			continue
		var idef := ItemDatabase.get_item(item_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)

		var desc_lbl := Label.new()
		desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var equipped_mark := " [ĐANG MẶC]" if equip.values().has(item_id) else ""
		desc_lbl.text = "%s x%d%s\n%s" % [idef["name"], qty, equipped_mark, idef["desc"]]
		desc_lbl.add_theme_font_size_override("font_size", 15)
		row.add_child(desc_lbl)

		var btn := Button.new()
		var is_cons := int(idef["category"]) == ItemDatabase.ItemCategory.CONSUMABLE
		btn.text = "DÙNG" if is_cons else "TRANG BỊ"
		btn.custom_minimum_size = Vector2(115, 44)
		var captured_id := String(item_id)
		btn.pressed.connect(func() -> void:
			if has_node("/root/AudioManager"):
				get_node("/root/AudioManager").call("play_ui", "ui_click")
			var msg := String(sm.call("use_or_equip_item", captured_id, _player_ref))
			_feedback_label.text = "✦ " + msg
			_refresh_stats_and_inventory()
		)
		row.add_child(btn)
		_items_vbox.add_child(row)

func _open_settings() -> void:
	if not _settings_modal and ResourceLoader.exists("res://scenes/ui/settings_menu.tscn"):
		_settings_modal = (load("res://scenes/ui/settings_menu.tscn") as PackedScene).instantiate() as Control
		_root_ctrl.add_child(_settings_modal)
	if _settings_modal:
		_settings_modal.visible = true
