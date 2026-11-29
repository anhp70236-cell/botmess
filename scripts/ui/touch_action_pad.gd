class_name TouchActionPad
extends Control
## Cụm nút cảm ứng đa điểm bên phải màn hình ngang iPhone: Đánh thường, Né, Nhảy và Kỹ năng 1-2-3 kèm hiển thị Hồi chiêu & Năng lượng.

signal action_triggered(action_name: String)

const BUTTON_SPECS := {
	"attack": {"label": "ĐÁNH", "radius": 62.0, "offset": Vector2(-98, -94), "color": Color(0.84, 0.28, 0.20, 0.86), "icon": "res://assets/icons/icon_attack.png"},
	"dodge": {"label": "NÉ", "radius": 44.0, "offset": Vector2(-218, -56), "color": Color(0.16, 0.52, 0.78, 0.84), "icon": "res://assets/icons/icon_dodge.png"},
	"jump": {"label": "NHẢY", "radius": 44.0, "offset": Vector2(-64, -218), "color": Color(0.18, 0.62, 0.44, 0.84), "icon": "res://assets/icons/icon_jump.png"},
	"skill_1": {"label": "XOÁY KIẾM", "radius": 45.0, "offset": Vector2(-226, -158), "color": Color(0.14, 0.54, 0.86, 0.86), "icon": "res://assets/icons/skill_whirlwind.png"},
	"skill_2": {"label": "KIẾM QUANG", "radius": 45.0, "offset": Vector2(-164, -242), "color": Color(0.52, 0.26, 0.84, 0.86), "icon": "res://assets/icons/skill_wave.png"},
	"skill_3": {"label": "THIÊN PHẠT", "radius": 48.0, "offset": Vector2(-72, -326), "color": Color(0.84, 0.54, 0.10, 0.90), "icon": "res://assets/icons/skill_thunder.png"},
}

var _pressed_touches: Dictionary = {} # touch_index -> action_name
var _cooldowns: Dictionary = {
	"skill_1": {"rem": 0.0, "max": 5.0, "cost": 20.0},
	"skill_2": {"rem": 0.0, "max": 7.0, "cost": 28.0},
	"skill_3": {"rem": 0.0, "max": 12.0, "cost": 45.0},
	"dodge": {"rem": 0.0, "max": 0.85, "cost": 0.0},
}
var _current_energy: float = 100.0
var _icons: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	for key in BUTTON_SPECS.keys():
		var path: String = BUTTON_SPECS[key]["icon"]
		if ResourceLoader.exists(path):
			_icons[key] = load(path) as Texture2D

func update_skill_cooldown(action_key: String, remaining: float, max_cd: float, energy_cost: float = 0.0) -> void:
	_cooldowns[action_key] = {"rem": maxf(0.0, remaining), "max": maxf(0.01, max_cd), "cost": energy_cost}
	queue_redraw()

func set_current_energy(energy_val: float) -> void:
	_current_energy = energy_val
	queue_redraw()

func get_button_center(action_key: String) -> Vector2:
	var anchor := size
	return anchor + (BUTTON_SPECS[action_key]["offset"] as Vector2)

func is_point_on_any_button(global_pt: Vector2) -> bool:
	var local_pt := get_global_transform_with_canvas().affine_inverse() * global_pt
	return _hit_test_button(local_pt) != ""

func _hit_test_button(local_pt: Vector2) -> String:
	for key in BUTTON_SPECS.keys():
		var center := get_button_center(key)
		var rad: float = BUTTON_SPECS[key]["radius"]
		if local_pt.distance_to(center) <= rad + 8.0:
			return key
	return ""

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		var local_pt := get_global_transform_with_canvas().affine_inverse() * st.position
		if st.pressed:
			var hit := _hit_test_button(local_pt)
			if hit != "":
				_pressed_touches[st.index] = hit
				action_triggered.emit(hit)
				queue_redraw()
				get_viewport().set_input_as_handled()
		else:
			if _pressed_touches.has(st.index):
				_pressed_touches.erase(st.index)
				queue_redraw()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	for key in BUTTON_SPECS.keys():
		var spec: Dictionary = BUTTON_SPECS[key]
		var center := get_button_center(key)
		var rad: float = spec["radius"]
		var is_down := _pressed_touches.values().has(key)
		var draw_rad := rad * (0.93 if is_down else 1.0)
		var col: Color = spec["color"]

		var cd_info: Dictionary = _cooldowns.get(key, {"rem": 0.0, "max": 1.0, "cost": 0.0})
		var rem: float = cd_info["rem"]
		var cost: float = cd_info["cost"]
		var low_energy := cost > 0.0 and _current_energy < cost

		if rem > 0.01 or low_energy:
			col = col.darkened(0.52)

		draw_circle(center, draw_rad, col)
		draw_arc(center, draw_rad, 0.0, TAU, 40, Color(1.0, 0.88, 0.54, 0.94), 3.0, true)

		var tex: Texture2D = _icons.get(key, null)
		if tex:
			var icon_sz := Vector2(draw_rad * 1.08, draw_rad * 1.08)
			draw_texture_rect(tex, Rect2(center - icon_sz * 0.5 - Vector2(0, 6), icon_sz), false, Color(1, 1, 1, 0.92))

		# Nhãn tiếng Việt dưới tâm nút
		var lbl: String = spec["label"]
		var fsize := 13 if rad < 55.0 else 16
		var tsize := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		draw_string(font, Vector2(center.x - tsize.x * 0.5, center.y + draw_rad - 10.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(1, 0.97, 0.88))

		# Hiển thị năng lượng tiêu hao
		if cost > 0.0:
			var cost_txt := "%d NL" % int(cost)
			var c_col := Color(1.0, 0.38, 0.38) if low_energy else Color(0.56, 0.88, 1.0)
			var c_sz := font.get_string_size(cost_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
			draw_string(font, Vector2(center.x - c_sz.x * 0.5, center.y - draw_rad + 15.0), cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c_col)

		# Vòng quét thời gian hồi chiêu thực tế
		if rem > 0.01:
			var ratio := clampf(rem / float(cd_info["max"]), 0.0, 1.0)
			draw_arc(center, draw_rad - 4.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 36, Color(0.18, 0.88, 1.0, 0.95), 6.0, true)
			var cd_txt := "%.1fs" % rem
			var cd_sz := font.get_string_size(cd_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 17)
			draw_string(font, Vector2(center.x - cd_sz.x * 0.5, center.y + 6.0), cd_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1.0, 0.95, 0.45))
