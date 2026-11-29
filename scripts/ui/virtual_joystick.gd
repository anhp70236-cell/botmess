class_name TouchMoveJoystick
extends Control
## Joystick cảm ứng đa điểm bên trái cho màn hình ngang iPhone: hỗ trợ 8 hướng & analog mượt (Đi bộ / Chạy / Nước rút).

signal joystick_updated(move_vec: Vector2, sprint_active: bool)

@export var base_radius: float = 92.0
@export var knob_radius: float = 38.0
@export var deadzone: float = 0.14
@export var sprint_threshold: float = 0.84
@export var snap_8_directions: bool = false

var _active_touch_index: int = -1
var _center_pos: Vector2 = Vector2.ZERO
var _default_center: Vector2 = Vector2.ZERO
var _knob_offset: Vector2 = Vector2.ZERO
var _output_vector: Vector2 = Vector2.ZERO
var _is_sprinting: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(_recalculate_center)
	_recalculate_center()

func _recalculate_center() -> void:
	_default_center = size * 0.5
	if _active_touch_index == -1:
		_center_pos = _default_center
		_knob_offset = Vector2.ZERO
	queue_redraw()

func get_move_vector() -> Vector2:
	return _output_vector

func is_sprinting() -> bool:
	return _is_sprinting

## Cho phép bộ kiểm thử tự động hoặc bàn phím giả lập đầu vào trực tiếp
func set_simulated_input(raw_vec: Vector2) -> void:
	var clamped := raw_vec.limit_length(1.0)
	_knob_offset = clamped * base_radius
	_compute_output_from_offset()
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _active_touch_index == -1:
			_active_touch_index = st.index
			_center_pos = st.position.clamp(
				Vector2(base_radius, base_radius),
				Vector2(maxf(base_radius, size.x - base_radius), maxf(base_radius, size.y - base_radius))
			)
			_update_knob(st.position)
			accept_event()
		elif not st.pressed and st.index == _active_touch_index:
			_release_joystick()
			accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _active_touch_index:
			_update_knob(sd.position)
			accept_event()

func _input(event: InputEvent) -> void:
	# Đảm bảo nhả ngón tay ngoài vùng Control vẫn reset Joystick an toàn
	if _active_touch_index != -1 and event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if not st.pressed and st.index == _active_touch_index:
			_release_joystick()
	elif _active_touch_index != -1 and event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _active_touch_index:
			var local_pos := get_global_transform_with_canvas().affine_inverse() * sd.position
			_update_knob(local_pos)

func _update_knob(local_pos: Vector2) -> void:
	var delta := local_pos - _center_pos
	if delta.length() > base_radius:
		delta = delta.normalized() * base_radius
	_knob_offset = delta
	_compute_output_from_offset()
	queue_redraw()

func _compute_output_from_offset() -> void:
	var norm := _knob_offset / maxf(base_radius, 1.0)
	var mag := norm.length()
	if mag < deadzone:
		_output_vector = Vector2.ZERO
		_is_sprinting = false
	else:
		var rescaled_mag := clampf((mag - deadzone) / (1.0 - deadzone), 0.0, 1.0)
		var dir := norm.normalized()
		if snap_8_directions:
			var step_angle := PI / 4.0
			var snapped_ang := roundf(dir.angle() / step_angle) * step_angle
			dir = Vector2.from_angle(snapped_ang)
		_output_vector = dir * rescaled_mag
		_is_sprinting = rescaled_mag >= sprint_threshold
	joystick_updated.emit(_output_vector, _is_sprinting)

func _release_joystick() -> void:
	_active_touch_index = -1
	_center_pos = _default_center
	_knob_offset = Vector2.ZERO
	_output_vector = Vector2.ZERO
	_is_sprinting = false
	joystick_updated.emit(Vector2.ZERO, false)
	queue_redraw()

func _draw() -> void:
	var c := _center_pos if _center_pos != Vector2.ZERO else size * 0.5
	draw_circle(c, base_radius, Color(0.06, 0.10, 0.18, 0.52))
	draw_arc(c, base_radius, 0.0, TAU, 48, Color(0.92, 0.74, 0.34, 0.78), 3.0, true)
	draw_arc(c, base_radius * sprint_threshold, 0.0, TAU, 36, Color(0.45, 0.82, 1.0, 0.25), 1.5, true)

	# 8 vạch chỉ hướng
	for i in range(8):
		var a := i * (PI / 4.0)
		var p1 := c + Vector2.from_angle(a) * (base_radius - 11.0)
		var p2 := c + Vector2.from_angle(a) * (base_radius - 4.0)
		draw_line(p1, p2, Color(1.0, 0.86, 0.52, 0.55), 2.0, true)

	var knob_pos := c + _knob_offset
	var knob_col := Color(0.32, 0.85, 1.0, 0.88) if _is_sprinting else Color(0.96, 0.78, 0.34, 0.88)
	draw_circle(knob_pos, knob_radius, knob_col)
	draw_arc(knob_pos, knob_radius, 0.0, TAU, 32, Color(1.0, 0.96, 0.84, 0.95), 2.5, true)
