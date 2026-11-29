extends Node3D
## Điều phối thế giới gameplay chính: quản lý Bản đồ hiện tại, Nhân vật, Camera góc nhìn thứ ba, HUD cảm ứng, Menu Tạm dừng và Chuyển cảnh.

var player: PlayerController
var camera_rig: ThirdPersonCamera
var hud: HUDController
var active_map_node: Node3D
var fade_rect: ColorRect

var _pause_menu: Node
var _result_screen: Node
var _ios_optimizer: Node

func _ready() -> void:
	_setup_core_entities()
	load_map(GameManager.current_map_id, GameManager.pending_spawn_tag, false)

func _setup_core_entities() -> void:
	var map_holder := get_node_or_null("MapContainer") as Node3D
	if not map_holder:
		map_holder = Node3D.new()
		map_holder.name = "MapContainer"
		add_child(map_holder)

	var player_packed := load("res://scenes/player/player.tscn") as PackedScene
	player = player_packed.instantiate() as PlayerController
	player.name = "Player"
	add_child(player)

	camera_rig = ThirdPersonCamera.new()
	camera_rig.name = "ThirdPersonCamera"
	add_child(camera_rig)
	player.set_camera_rig(camera_rig)

	var hud_packed := load("res://scenes/ui/hud.tscn") as PackedScene
	hud = hud_packed.instantiate() as HUDController
	add_child(hud)
	hud.bind_player(player, camera_rig)
	hud.pause_requested.connect(_open_pause_menu)
	hud.inventory_requested.connect(_open_inventory_panel)

	player.player_died.connect(_on_player_died)

	# Lớp phủ chuyển bản đồ mượt
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 20
	fade_layer.name = "TransitionLayer"
	add_child(fade_layer)
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0.02, 0.03, 0.06, 0.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_layer.add_child(fade_rect)

	if has_node("/root/SaveManager"):
		get_node("/root/SaveManager").call("apply_to_player", player)
		if hud:
			hud.update_gold(int(get_node("/root/SaveManager").call("get_gold")))

	if ResourceLoader.exists("res://scenes/ui/pause_menu.tscn"):
		var pm_packed := load("res://scenes/ui/pause_menu.tscn") as PackedScene
		if pm_packed:
			_pause_menu = pm_packed.instantiate()
			add_child(_pause_menu)
			if _pause_menu.has_method("bind_world"):
				_pause_menu.call("bind_world", self, player, hud)

	if ResourceLoader.exists("res://scenes/ui/result_screen.tscn"):
		var rs_packed := load("res://scenes/ui/result_screen.tscn") as PackedScene
		if rs_packed:
			_result_screen = rs_packed.instantiate()
			add_child(_result_screen)

	if ResourceLoader.exists("res://scripts/systems/ios_optimizer.gd"):
		var opt_cls := load("res://scripts/systems/ios_optimizer.gd")
		_ios_optimizer = opt_cls.new()
		_ios_optimizer.name = "IOSOptimizer"
		add_child(_ios_optimizer)

func load_map(map_id: String, spawn_tag: String = "default", with_fade: bool = true) -> void:
	if GameManager.is_transitioning:
		return
	GameManager.is_transitioning = true
	GameManager.map_transition_started.emit(map_id)

	if with_fade and fade_rect:
		var tw_in := create_tween()
		tw_in.tween_property(fade_rect, "color:a", 1.0, 0.28)
		await tw_in.finished

	# Giải phóng toàn bộ tài nguyên bản đồ cũ & thu hồi Object Pool để tránh rò rỉ RAM trên iOS
	if has_node("/root/ObjectPool"):
		get_node("/root/ObjectPool").call("reclaim_all_active")

	var map_holder := get_node("MapContainer") as Node3D
	if active_map_node and is_instance_valid(active_map_node):
		active_map_node.queue_free()
		active_map_node = null
		await get_tree().process_frame

	GameManager.current_map_id = map_id
	var scene_path: String = GameManager.MAP_SCENES.get(map_id, "")
	if scene_path != "" and ResourceLoader.exists(scene_path):
		var map_packed := load(scene_path) as PackedScene
		if map_packed:
			active_map_node = map_packed.instantiate() as Node3D
			map_holder.add_child(active_map_node)
	else:
		active_map_node = _build_fallback_arena()
		map_holder.add_child(active_map_node)

	# Đặt vị trí xuất hiện theo cổng dịch chuyển
	var spawn_pos := Vector3(0.0, 1.2, 0.0)
	if active_map_node:
		var marker := active_map_node.find_child("Spawn_" + spawn_tag, true, false) as Node3D
		if not marker:
			marker = active_map_node.find_child("PlayerSpawn", true, false) as Node3D
		if marker:
			spawn_pos = marker.global_position
	player.velocity = Vector3.ZERO
	player.global_position = spawn_pos
	if camera_rig:
		camera_rig.set_follow_target(player)

	# Kết nối sự kiện Boss & Cổng chuyển bản đồ
	_wire_map_signals(active_map_node)
	if _ios_optimizer and _ios_optimizer.has_method("apply_to_current_map"):
		_ios_optimizer.call("apply_to_current_map")

	var title: String = GameManager.MAP_DISPLAY_NAMES.get(map_id, map_id)
	if hud:
		hud.hide_boss_hud()
		hud.update_map_title(title)
		hud.show_pickup_toast("Đã đặt chân tới: " + title)

	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_music", map_id)

	if has_node("/root/SaveManager"):
		get_node("/root/SaveManager").call("capture_from_player_and_save", player)

	if with_fade and fade_rect:
		var tw_out := create_tween()
		tw_out.tween_property(fade_rect, "color:a", 0.0, 0.32)
		await tw_out.finished

	GameManager.is_transitioning = false
	GameManager.map_transition_completed.emit(map_id)

func _wire_map_signals(map_root: Node3D) -> void:
	if not map_root:
		return
	for portal in get_tree().get_nodes_in_group("map_portals"):
		if portal.has_signal("portal_entered") and not portal.is_connected("portal_entered", _on_portal_entered):
			portal.connect("portal_entered", _on_portal_entered)
	for boss in get_tree().get_nodes_in_group("bosses"):
		if boss.has_signal("boss_hud_updated") and not boss.is_connected("boss_hud_updated", _on_boss_hud_updated):
			boss.connect("boss_hud_updated", _on_boss_hud_updated)
		if boss.has_signal("boss_defeated") and not boss.is_connected("boss_defeated", _on_boss_defeated):
			boss.connect("boss_defeated", _on_boss_defeated)

func _on_portal_entered(target_map_id: String, target_spawn_tag: String) -> void:
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_sfx", "portal_warp", "SFX")
	load_map(target_map_id, target_spawn_tag, true)

func _on_boss_hud_updated(boss_title: String, cur_hp: float, max_hp_val: float, phase: int) -> void:
	if hud:
		if cur_hp <= 0.0:
			hud.hide_boss_hud()
		else:
			hud.show_boss_hud(boss_title, cur_hp, max_hp_val, phase)

func _on_boss_defeated(boss_id: String, boss_title: String) -> void:
	if hud:
		hud.hide_boss_hud()
		hud.show_pickup_toast("Đã tiêu diệt " + boss_title + "!")
	if has_node("/root/SaveManager"):
		var sm := get_node("/root/SaveManager")
		sm.call("mark_boss_defeated", boss_id)
		sm.call("capture_from_player_and_save", player)
		if bool(sm.call("are_all_bosses_defeated")) and _result_screen and _result_screen.has_method("show_victory"):
			_result_screen.call("show_victory", player)

func _on_player_died() -> void:
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_music", "game_over")
	if _result_screen and _result_screen.has_method("show_game_over"):
		_result_screen.call("show_game_over", player)

func _open_pause_menu() -> void:
	if _pause_menu and _pause_menu.has_method("open_pause"):
		_pause_menu.call("open_pause", false)

func _open_inventory_panel() -> void:
	if _pause_menu and _pause_menu.has_method("open_pause"):
		_pause_menu.call("open_pause", true)

func _build_fallback_arena() -> Node3D:
	var root := Node3D.new()
	root.name = "ArenaGround"
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120.0, 1.0, 120.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(col)
	var mesh_inst := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120.0, 120.0)
	mesh_inst.mesh = plane
	body.add_child(mesh_inst)
	root.add_child(body)
	var sp := Marker3D.new()
	sp.name = "PlayerSpawn"
	sp.position = Vector3(0.0, 0.2, 0.0)
	root.add_child(sp)
	return root
