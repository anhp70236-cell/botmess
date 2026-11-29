extends Control
## Màn hình Cài đặt (Settings) tiếng Việt: Âm lượng Music / SFX / UI, Chất lượng đồ họa (THẤP / TRUNG BÌNH / CAO), Độ nhạy Camera & Hiển thị FPS.

signal closed()

var _music_slider: HSlider
var _sfx_slider: HSlider
var _ui_slider: HSlider
var _sens_slider: HSlider
var _quality_opt: OptionButton
var _fps_check: CheckButton

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_sync_from_saved_settings()

func _build_ui() -> void:
	var dimmer := ColorRect.new()
	dimmer.color = Color(0.01, 0.02, 0.05, 0.76)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 490)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -360
	panel.offset_top = -245
	panel.offset_right = 360
	panel.offset_bottom = 245
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.16, 0.96)
	sb.border_color = Color(0.92, 0.74, 0.32, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "⚙ CÀI ĐẶT TRÒ CHƠI & HIỆU NĂNG iOS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	vbox.add_child(title)

	_music_slider = _add_slider_row(vbox, "Âm lượng Nhạc nền (Music):", 0.0, 1.0, 0.05, 0.80)
	_sfx_slider = _add_slider_row(vbox, "Âm lượng Hiệu ứng (SFX):", 0.0, 1.0, 0.05, 0.90)
	_ui_slider = _add_slider_row(vbox, "Âm lượng Giao diện (UI):", 0.0, 1.0, 0.05, 0.90)
	_sens_slider = _add_slider_row(vbox, "Độ nhạy Xoay Camera:", 0.30, 2.20, 0.05, 1.0)

	var q_row := HBoxContainer.new()
	var q_lbl := Label.new()
	q_lbl.text = "Chất lượng Đồ họa 3D:"
	q_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_lbl.add_theme_font_size_override("font_size", 19)
	q_row.add_child(q_lbl)

	_quality_opt = OptionButton.new()
	_quality_opt.custom_minimum_size = Vector2(310, 42)
	_quality_opt.add_item("THẤP — Ưu tiên 60 FPS ổn định", 0)
	_quality_opt.add_item("TRUNG BÌNH — Cân bằng hình ảnh & FPS", 1)
	_quality_opt.add_item("CAO — Bóng đổ & Hiệu ứng tối đa", 2)
	q_row.add_child(_quality_opt)
	vbox.add_child(q_row)

	_fps_check = CheckButton.new()
	_fps_check.text = "Hiển thị bộ đếm FPS thời gian thực trên HUD"
	_fps_check.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_fps_check)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_row)

	var btn_save := Button.new()
	btn_save.text = "✔ LƯU & ÁP DỤNG"
	btn_save.custom_minimum_size = Vector2(220, 50)
	btn_save.pressed.connect(_on_apply_and_close)
	btn_row.add_child(btn_save)

	_music_slider.value_changed.connect(func(_v: float) -> void: _preview_audio())
	_sfx_slider.value_changed.connect(func(_v: float) -> void: _preview_audio())
	_ui_slider.value_changed.connect(func(_v: float) -> void: _preview_audio())

func _add_slider_row(parent: VBoxContainer, label_txt: String, min_v: float, max_v: float, step_v: float, def_v: float) -> HSlider:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(300, 0)
	lbl.add_theme_font_size_override("font_size", 18)
	row.add_child(lbl)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = def_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(260, 32)
	row.add_child(sl)
	parent.add_child(row)
	return sl

func _sync_from_saved_settings() -> void:
	if not has_node("/root/SaveManager"):
		return
	var s: Dictionary = get_node("/root/SaveManager").get("state").get("settings", {})
	_music_slider.value = float(s.get("music_vol", 0.80))
	_sfx_slider.value = float(s.get("sfx_vol", 0.90))
	_ui_slider.value = float(s.get("ui_vol", 0.90))
	_sens_slider.value = float(s.get("camera_sensitivity", 1.0))
	_quality_opt.selected = clampi(int(s.get("graphics_quality", 2)), 0, 2)
	_fps_check.button_pressed = bool(s.get("show_fps", false))

func _preview_audio() -> void:
	if has_node("/root/AudioManager"):
		var am := get_node("/root/AudioManager")
		am.call("set_bus_linear_volume", "Music", _music_slider.value)
		am.call("set_bus_linear_volume", "SFX", _sfx_slider.value)
		am.call("set_bus_linear_volume", "UI", _ui_slider.value)

func _on_apply_and_close() -> void:
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_ui", "ui_click")
	if has_node("/root/SaveManager"):
		get_node("/root/SaveManager").call("update_settings", {
			"music_vol": _music_slider.value,
			"sfx_vol": _sfx_slider.value,
			"ui_vol": _ui_slider.value,
			"graphics_quality": _quality_opt.selected,
			"camera_sensitivity": _sens_slider.value,
			"show_fps": _fps_check.button_pressed,
		})
	visible = false
	closed.emit()
