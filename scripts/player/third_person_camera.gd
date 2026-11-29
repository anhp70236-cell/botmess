class_name ThirdPersonCamera
extends Node3D
## Camera góc nhìn thứ ba bám mượt theo nhân vật, giới hạn góc ngẩng/cúi, tự né tường bằng SpringArm3D và xoay cảm ứng nửa phải màn hình.

@export var target_path: NodePath
@export var follow_offset: Vector3 = Vector3(0.0, 1.55, 0.0)
@export var follow_smoothness: float = 14.0
@export var rotation_smoothness: float = 18.0
@export var arm_length: float = 4.65
@export var min_pitch_deg: float = -46.0
@export var max_pitch_deg: float = 22.0
@export var base_touch_sensitivity: float = 0.22

var spring_arm: SpringArm3D
var camera: Camera3D
var target_node: Node3D

var _target_yaw_deg: float = 0.0
var _target_pitch_deg: float = -16.0
var _current_yaw_deg: float = 0.0
var _current_pitch_deg: float = -16.0
var _look_touch_index: int = -1
var _blocked_ui_rects: Array[Control] = []

func _ready() -> void:
	top_level = true
	if not target_path.is_empty():
		target_node = get_node_or_null(target_path) as Node3D

	spring_arm = get_node_or_null("SpringArm3D") as SpringArm3D
	if not spring_arm:
		spring_arm = SpringArm3D.new()
		spring_arm.name = "SpringArm3D"
		var sphere := SphereShape3D.new()
		sphere.radius = 0.26
		spring_arm.shape = sphere
		spring_arm.spring_length = arm_length
		spring_arm.collision_mask = 1 # Chỉ va chạm lớp World (tường, đá, địa hình), không vướng Player/Quái
		spring_arm.margin = 0.12
		add_child(spring_arm)

	camera = spring_arm.get_node_or_null("Camera3D") as Camera3D
	if not camera:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		camera.fov = 62.0
		camera.near = 0.1
		camera.far = 220.0
		camera.current = true
		spring_arm.add_child(camera)

	if target_node:
		global_position = target_node.global_position + follow_offset
	_apply_angles_immediate()

func register_ui_blocker(ctrl: Control) -> void:
	if ctrl and not _blocked_ui_rects.has(ctrl):
		_blocked_ui_rects.append(ctrl)

func set_follow_target(node: Node3D) -> void:
	target_node = node
	if target_node:
		global_position = target_node.global_position + follow_offset

func get_yaw_radians() -> float:
	return deg_to_rad(_current_yaw_deg)

func apply_look_delta(pixel_delta: Vector2) -> void:
	var sens := base_touch_sensitivity * GameManager.camera_sensitivity
	_target_yaw_deg -= pixel_delta.x * sens
	_target_pitch_deg = clampf(_target_pitch_deg - pixel_delta.y * sens * 0.82, min_pitch_deg, max_pitch_deg)

func _apply_angles_immediate() -> void:
	_current_yaw_deg = _target_yaw_deg
	_current_pitch_deg = _target_pitch_deg
	rotation_degrees = Vector3(_current_pitch_deg, _current_yaw_deg, 0.0)

func _is_over_interactive_button(screen_pos: Vector2) -> bool:
	for ctrl in _blocked_ui_rects:
		if is_instance_valid(ctrl) and ctrl.is_visible_in_tree():
			if ctrl.get_global_rect().grow(10.0).has_point(screen_pos):
				return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	var vp_width := get_viewport().get_visible_rect().size.x
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			# Chỉ nhận vuốt xoay camera ở nửa phải màn hình và không đè lên các nút kỹ năng
			if _look_touch_index == -1 and st.position.x >= vp_width * 0.42 and not _is_over_interactive_button(st.position):
				_look_touch_index = st.index
		else:
			if st.index == _look_touch_index:
				_look_touch_index = -1
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _look_touch_index:
			apply_look_delta(sd.relative)

func _physics_process(delta: float) -> void:
	if target_node and is_instance_valid(target_node):
		var desired_pos := target_node.global_position + follow_offset
		var pos_alpha := 1.0 - exp(-follow_smoothness * delta)
		global_position = global_position.lerp(desired_pos, pos_alpha)

	var rot_alpha := 1.0 - exp(-rotation_smoothness * delta)
	_current_yaw_deg = lerpf(_current_yaw_deg, _target_yaw_deg, rot_alpha)
	_current_pitch_deg = lerpf(_current_pitch_deg, _target_pitch_deg, rot_alpha)
	rotation_degrees = Vector3(_current_pitch_deg, _current_yaw_deg, 0.0)
