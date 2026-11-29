extends CanvasLayer
## Màn hình Chiến Thắng (Victory) & Thất Bại (Game Over) tiếng Việt có hoạt ảnh xuất hiện, âm thanh riêng và nút Chơi lại / Về Menu Chính.

var _root: Control
var _title_lbl: Label
var _summary_lbl: Label
var _card: PanelContainer

func _ready() -> void:
	layer = 16
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dimmer := ColorRect.new()
	dimmer.color = Color(0.01, 0.01, 0.04, 0.82)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dimmer)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(680, 380)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_card.offset_left = -340
	_card.offset_top = -190
	_card.offset_right = 340
	_card.offset_bottom = 190
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.18, 0.96)
	sb.border_color = Color(1.0, 0.82, 0.36, 0.96)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 32
	sb.content_margin_right = 32
	sb.content_margin_top = 28
	sb.content_margin_bottom = 28
	_card.add_theme_stylebox_override("panel", sb)
	_root.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	_card.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 36)
	vbox.add_child(_title_lbl)

	_summary_lbl = Label.new()
	_summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_lbl.add_theme_font_size_override("font_size", 20)
	vbox.add_child(_summary_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_row)

	var btn_retry := Button.new()
	btn_retry.text = "⚔ CHƠI LẠI / TIẾP TỤC"
	btn_retry.custom_minimum_size = Vector2(230, 52)
	btn_retry.pressed.connect(_on_retry_pressed)
	btn_row.add_child(btn_retry)

	var btn_menu := Button.new()
	btn_menu.text = "🏠 VỀ MENU CHÍNH"
	btn_menu.custom_minimum_size = Vector2(210, 52)
	btn_menu.pressed.connect(func() -> void:
		visible = false
		GameManager.return_to_main_menu()
	)
	btn_row.add_child(btn_menu)

func show_victory(player: PlayerController) -> void:
	visible = true
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_music", "victory")
	_title_lbl.text = "👑 CHIẾN THẮNG SỬ THI!"
	_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34))
	var high := int(get_node("/root/SaveManager").get("state").get("high_score", 0)) if has_node("/root/SaveManager") else 0
	var lvl := player.level if player else 1
	_summary_lbl.text = "Bạn đã thanh tẩy Rừng Thiêng và tiêu diệt Minh Vương Hắc Động!\nCấp độ đạt được: %d  •  Điểm cao kỷ lục: %d" % [lvl, high]
	_animate_card()

func show_game_over(player: PlayerController) -> void:
	visible = true
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_music", "game_over")
	_title_lbl.text = "💀 HIỆP SĨ NGÃ XUỐNG"
	_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.36, 0.38))
	var lvl := player.level if player else 1
	_summary_lbl.text = "Hành trình tạm gián đoạn tại Cấp %d.\nHãy cường hóa trang bị và phục thù!" % lvl
	_animate_card()

func _animate_card() -> void:
	_card.modulate.a = 0.0
	_card.scale = Vector2(0.88, 0.88)
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_card, "modulate:a", 1.0, 0.35)
	tw.parallel().tween_property(_card, "scale", Vector2.ONE, 0.35)

func _on_retry_pressed() -> void:
	visible = false
	get_tree().paused = false
	if has_node("/root/SaveManager") and bool(get_node("/root/SaveManager").call("has_valid_save")):
		var sm := get_node("/root/SaveManager")
		sm.call("load_game")
		sm.get("state")["current_hp"] = sm.get("state")["max_hp"]
		sm.call("save_game")
		get_tree().change_scene_to_file("res://scenes/main/game_world.tscn")
	else:
		GameManager.start_new_game()
