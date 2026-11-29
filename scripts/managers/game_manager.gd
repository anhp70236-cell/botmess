extends Node
## Quản lý vòng đời trò chơi, chuyển bản đồ, chất lượng đồ họa iOS (LOW/MEDIUM/HIGH), Hit-Stop và Safe Area.

signal graphics_quality_changed(preset_index: int)
signal map_transition_started(target_map_id: String)
signal map_transition_completed(target_map_id: String)
signal fps_visibility_changed(visible: bool)

enum GraphicsPreset {
	LOW = 0,
	MEDIUM = 1,
	HIGH = 2,
}

const MAP_SCENES := {
	"forest": "res://scenes/maps/map_fantasy_forest.tscn",
	"cave": "res://scenes/maps/map_dark_cave.tscn",
}

const MAP_DISPLAY_NAMES := {
	"forest": "Rừng Thiêng Huyền Ảo",
	"cave": "Hang Động Hắc Ám",
}

var current_map_id: String = "forest"
var pending_spawn_tag: String = "default"
var graphics_quality: int = GraphicsPreset.HIGH
var camera_sensitivity: float = 1.0
var show_fps: bool = false
var is_transitioning: bool = false
var _hit_stop_remaining: float = 0.0
var _is_in_hit_stop: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Engine.max_fps = 60
	apply_graphics_quality(graphics_quality)

func _process(delta: float) -> void:
	if _is_in_hit_stop:
		_hit_stop_remaining -= delta / maxf(Engine.time_scale, 0.01)
		if _hit_stop_remaining <= 0.0:
			_is_in_hit_stop = false
			if not get_tree().paused:
				Engine.time_scale = 1.0

## Hiệu ứng khựng đòn nhẹ (Hit-Stop) tạo cảm giác chém trúng lực mạnh mà không gây tụt FPS
func trigger_hit_stop(duration_sec: float = 0.045, slow_scale: float = 0.12) -> void:
	if get_tree().paused:
		return
	_is_in_hit_stop = true
	_hit_stop_remaining = maxf(_hit_stop_remaining, duration_sec)
	Engine.time_scale = clampf(slow_scale, 0.05, 1.0)

## Áp dụng 3 mức đồ họa tối ưu iPhone (LOW / MEDIUM / HIGH)
func apply_graphics_quality(preset_index: int) -> void:
	graphics_quality = clampi(preset_index, GraphicsPreset.LOW, GraphicsPreset.HIGH)
	var vp := get_viewport()
	if vp:
		match graphics_quality:
			GraphicsPreset.LOW:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.scaling_3d_scale = 0.80
				RenderingServer.directional_shadow_atlas_set_size(1024, true)
			GraphicsPreset.MEDIUM:
				vp.msaa_3d = Viewport.MSAA_2X
				vp.scaling_3d_scale = 0.92
				RenderingServer.directional_shadow_atlas_set_size(2048, true)
			GraphicsPreset.HIGH:
				vp.msaa_3d = Viewport.MSAA_2X
				vp.scaling_3d_scale = 1.0
				RenderingServer.directional_shadow_atlas_set_size(4096, true)
	graphics_quality_changed.emit(graphics_quality)

func set_show_fps(enabled: bool) -> void:
	show_fps = enabled
	fps_visibility_changed.emit(show_fps)

## Tính toán lề Safe Area thực tế của iPhone (Dynamic Island, tai thỏ, thanh Home dưới đáy)
func get_safe_area_margins() -> Dictionary:
	var win_size := Vector2(DisplayServer.window_get_size())
	if win_size.x <= 1.0 or win_size.y <= 1.0:
		return {"left": 36, "top": 18, "right": 36, "bottom": 20}
	var safe_rect := Rect2(DisplayServer.get_display_safe_area())
	if safe_rect.size.x <= 1.0 or safe_rect.size.y <= 1.0:
		return {"left": 36, "top": 18, "right": 36, "bottom": 20}
	var vp_size := get_viewport().get_visible_rect().size
	var sx := vp_size.x / win_size.x
	var sy := vp_size.y / win_size.y
	var left := maxi(24, int(safe_rect.position.x * sx))
	var top := maxi(14, int(safe_rect.position.y * sy))
	var right := maxi(24, int((win_size.x - (safe_rect.position.x + safe_rect.size.x)) * sx))
	var bottom := maxi(16, int((win_size.y - (safe_rect.position.y + safe_rect.size.y)) * sy))
	return {"left": left, "top": top, "right": right, "bottom": bottom}

func start_new_game() -> void:
	current_map_id = "forest"
	pending_spawn_tag = "default"
	if has_node("/root/SaveManager"):
		get_node("/root/SaveManager").call("reset_for_new_game")
	if ResourceLoader.exists("res://scenes/main/game_world.tscn"):
		get_tree().change_scene_to_file("res://scenes/main/game_world.tscn")

func continue_saved_game() -> bool:
	if has_node("/root/SaveManager"):
		var sm := get_node("/root/SaveManager")
		if sm.call("load_game"):
			if ResourceLoader.exists("res://scenes/main/game_world.tscn"):
				get_tree().change_scene_to_file("res://scenes/main/game_world.tscn")
				return true
	return false

func return_to_main_menu() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
